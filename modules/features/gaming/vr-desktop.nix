{inputs, ...}: {
  flake.homeModules.vrDesktop = {
    lib,
    pkgs,
    ...
  }: let
    vr-desktop = pkgs.writeShellApplication {
      name = "vr-desktop";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.gawk
        pkgs.glib
        pkgs.gnused
        pkgs.jq
        pkgs.kdePackages.libkscreen
        pkgs.systemd
        inputs.skwd-wall.packages.${pkgs.stdenv.hostPlatform.system}.skwd-deck
      ];
      text = ''
        state="''${XDG_STATE_HOME:-$HOME/.local/state}/vr-desktop.json"
        server=(io.github.wivrn.Server /io/github/wivrn/Server)

        connected() {
          [[ "$(busctl --user --auto-start=no get-property "''${server[@]}" io.github.wivrn.Server HeadsetConnected 2> /dev/null)" == "b true" ]]
        }

        # Connector names can change between boots, UUIDs don't.
        uuids() {
          kscreen-doctor -o | sed 's/\x1b\[[0-9;]*m//g' \
            | awk '$1 == "Output:" {print $3, $4}' \
            | jq -Rn '[inputs | split(" ") | {(.[0]): .[1]}] | add // {}'
        }

        set_modes() {
          local args
          mapfile -t args
          if ((''${#args[@]})); then
            printf '%s\n' "''${args[@]}"
            kscreen-doctor "''${args[@]}"
          fi
        }

        enter() {
          echo "Headset connected"
          local displays resume
          displays="$(kscreen-doctor -j | jq --argjson uuids "$(uuids)" '[
            .outputs[] | select(.enabled) | . as $o
            | (.modes[] | select(.id == $o.currentModeId)) as $cur
            | select($cur.refreshRate > 61)
            | first(.modes[] | select(.size == $cur.size and (.refreshRate | round) == 60)) as $low
            | {name, uuid: $uuids[.name], old: $cur.name, new: $low.name}
          ]')" || return
          resume="$(skwd-helm outputs --json | jq 'any(.outputs[]; .manual_paused | not)' || echo false)"

          mkdir -p "$(dirname "$state")"
          jq -n --argjson displays "$displays" --argjson resume "''${resume:-false}" '$ARGS.named' > "$state"

          skwd-helm pause || true
          jq -r '.displays[] | "output.\(.name).mode.\(.new)"' "$state" | set_modes
        }

        leave() {
          echo "Headset disconnected"
          jq -r --argjson uuids "$(uuids)" '
            ($uuids | with_entries({key: .value, value: .key})) as $names
            | .displays[] | select($names[.uuid]) | "output.\($names[.uuid]).mode.\(.old)"
          ' "$state" | set_modes
          if jq -e .resume "$state" > /dev/null; then
            skwd-helm resume || true
          fi
          rm "$state"
        }

        sync_state() {
          if connected; then
            [[ -e "$state" ]] || enter
          elif [[ -e "$state" ]]; then
            # Ride out short Wi-Fi drops.
            sleep 20
            connected || leave
          fi
        }

        sync_state
        gdbus monitor --session --dest "''${server[0]}" --object-path "''${server[1]}" \
          | while read -r _; do sync_state; done
      '';
    };
  in {
    systemd.user.services.vr-desktop = {
      Unit = {
        Description = "Pause wallpapers and drop monitors to 60 Hz while a VR headset is connected";
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
      };

      Service = {
        ExecStart = lib.getExe vr-desktop;
        Restart = "always";
        RestartSec = "5s";
      };

      Install.WantedBy = ["graphical-session.target"];
    };
  };
}
