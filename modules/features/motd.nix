{...}: {
  flake.nixosModules.motd = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.doggate.motd;

    motd = pkgs.writeShellApplication {
      name = "motd";
      runtimeInputs = with pkgs; [coreutils gawk gnused procps iproute2 util-linux];
      # Best-effort probes: a failing one shouldn't abort the whole banner.
      bashOptions = ["pipefail"];
      text = ''
        RESET=$(printf '\033[0m')
        BOLD=$(printf '\033[1m')
        CYAN=$(printf '\033[0;36m')
        GREEN=$(printf '\033[0;32m')
        YELLOW=$(printf '\033[1;33m')
        RED=$(printf '\033[0;31m')
        DIM=$(printf '\033[2m')

        BAR_WIDTH=20

        _bar() {
          pct=''${1:-0}
          filled=$(( pct * BAR_WIDTH / 100 ))
          empty=$(( BAR_WIDTH - filled ))
          if [ "$pct" -ge 90 ]; then colour="$RED"
          elif [ "$pct" -ge 70 ]; then colour="$YELLOW"
          else colour="$GREEN"
          fi
          printf "%s[" "$colour"
          i=0; while [ $i -lt $filled ]; do printf "█"; i=$(( i + 1 )); done
          i=0; while [ $i -lt $empty ];  do printf "░"; i=$(( i + 1 )); done
          printf "]%s %3d%%" "$RESET" "$pct"
        }

        _label() { printf "  %s%-10s%s " "$BOLD" "$1" "$RESET"; }

        HOST=$(hostname)
        UPTIME=$(awk '{s=int($1); d=int(s/86400); h=int(s%86400/3600); m=int(s%3600/60);
          out=""; if (d) out=d "d "; if (d||h) out=out h "h "; print out m "m"}' /proc/uptime)
        LOAD=$(awk '{print $1 " / " $2 " / " $3}' /proc/loadavg)

        # "id" is matched by name because top glues fields together at 100.0 ("ni,100.0 id").
        CPU_IDLE=$(top -bn1 2>/dev/null | sed -n 's/^%Cpu.*[ ,]\([0-9.]*\) id.*/\1/p' | cut -d'.' -f1)
        CPU_PCT=$(( 100 - ''${CPU_IDLE:-100} ))

        RAM_TOTAL_KB=$(awk '/^MemTotal:/     {print $2}' /proc/meminfo)
        RAM_AVAIL_KB=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
        RAM_USED_KB=$(( RAM_TOTAL_KB - RAM_AVAIL_KB ))
        RAM_PCT=$(( RAM_USED_KB * 100 / RAM_TOTAL_KB ))
        RAM_USED=$(awk "BEGIN {printf \"%.1f\", $RAM_USED_KB/1048576}")
        RAM_TOTAL=$(awk "BEGIN {printf \"%.1f\", $RAM_TOTAL_KB/1048576}")

        SVC_ACTIVE=$(systemctl list-units --type=service --state=active --no-legend 2>/dev/null | wc -l)
        SVC_FAILED=$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}')

        IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if ($i=="src") print $(i+1); exit}')

        echo ""
        printf "%s%s  ╔══════════════════════════════════════════════╗%s\n" "$BOLD" "$CYAN" "$RESET"
        printf "%s%s  ║  🐕  %-38s  ║%s\n" "$BOLD" "$CYAN" "$HOST" "$RESET"
        printf "%s%s  ╚══════════════════════════════════════════════╝%s\n" "$BOLD" "$CYAN" "$RESET"
        echo ""
        _label "Uptime"; echo "$UPTIME"
        _label "Load";   printf "%s  %s(1m / 5m / 15m)%s\n" "$LOAD" "$DIM" "$RESET"
        _label "CPU";    _bar "$CPU_PCT"; echo ""
        _label "RAM";    _bar "$RAM_PCT"; printf "  %s%s / %s GiB%s\n" "$DIM" "$RAM_USED" "$RAM_TOTAL" "$RESET"

        # Only already-mounted paths, so an idle automount (e.g. a NAS share) is never woken.
        SEEN_DEVS=""
        for mnt in ${lib.escapeShellArgs cfg.disks}; do
          dev=$(findmnt -n -o SOURCE --mountpoint "$mnt" 2>/dev/null) || continue
          case " $SEEN_DEVS " in *" $dev "*) continue ;; esac
          SEEN_DEVS="$SEEN_DEVS $dev"
          read -r size used pct < <(timeout 2 df -h --output=size,used,pcent "$mnt" 2>/dev/null | awk 'NR==2 {print $1, $2, $3}') || continue
          _label "Disk"; _bar "''${pct%\%}"; printf "  %s%s / %s  %s%s\n" "$DIM" "$used" "$size" "$mnt" "$RESET"
        done

        if command -v nvidia-smi >/dev/null 2>&1; then
          timeout 3 nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,name \
            --format=csv,noheader,nounits 2>/dev/null |
          while IFS=', ' read -r util mused mtotal temp name; do
            _label "GPU"; _bar "$util"
            printf "  %s%s / %s MiB  %s°C  %s%s\n" "$DIM" "$mused" "$mtotal" "$temp" "$name" "$RESET"
          done
        fi

        _label "IP"; echo "$IP"

        if [ -S /run/docker.sock ] && [ -r /run/docker.sock ] && command -v docker >/dev/null 2>&1; then
          CTR=$(timeout 2 docker ps -q 2>/dev/null | wc -l)
          _label "Containers"; printf "%s%s running%s\n" "$GREEN" "$CTR" "$RESET"
        fi

        _label "Services"; printf "%s%s active%s" "$GREEN" "$SVC_ACTIVE" "$RESET"
        if [ -n "$SVC_FAILED" ]; then
          printf ", %s%s failed:%s\n" "$RED" "$(echo "$SVC_FAILED" | wc -l)" "$RESET"
          echo "$SVC_FAILED" | while IFS= read -r svc; do
            _label ""; printf "%s↳ %s%s\n" "$RED" "$svc" "$RESET"
          done
        else
          echo ""
        fi
        echo ""
      '';
    };
  in {
    options.doggate.motd.disks = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["/" "/var"];
      description = "Mountpoints shown in the login banner; unmounted ones and repeats of the same device are skipped.";
    };

    config = {
      environment.systemPackages = [motd];
      environment.interactiveShellInit = ''
        if [ "$SHLVL" -eq 1 ]; then ${lib.getExe motd}; fi
      '';
    };
  };
}
