set -o pipefail

if [ -n "$DISPATCH_GROUPS" ] && [ "$DISPATCH_GROUPS" != all ]; then
  groups=$DISPATCH_GROUPS
elif [ -n "$EVENT_SCHEDULE" ]; then
  groups=$(jq -r --arg cron "$EVENT_SCHEDULE" '.[$cron][]' <<<"$CADENCES")
else
  groups=$(jq -r '[.[][]] | .[]' <<<"$CADENCES")
fi

tmp=$(mktemp -d)

# Every patch listed in a pins.toml, one per line.
patches_in() {
  PINS=$1 nix eval --impure --raw --expr '
    let
      walk = v:
        if !builtins.isAttrs v then []
        else if v ? url then v.patches or []
        else builtins.concatMap walk (builtins.attrValues v);
    in
      builtins.concatStringsSep "\n" (walk (builtins.fromTOML (builtins.readFile (builtins.getEnv "PINS"))).inputs or {})
  ' | sort
}

# tack drops landed patches from the generated pins.toml only; remove them from
# the flake-file.inputs declaration too, or write-lock would add them back.
# Expects each patch on its own line, optionally with a comment line above it.
drop_patch() {
  local url=$1 files
  mapfile -t files < <(grep -rlF -- "\"$url\"" modules)
  if [ "${#files[@]}" -ne 1 ] || [ "$(grep -cF -- "\"$url\"" "${files[0]}")" -ne 1 ]; then
    echo "::error::tack dropped $url but it isn't declared exactly once under modules/, remove it by hand"
    return 1
  fi
  awk -v entry="\"$url\"" '
    { line[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        l = line[i]; gsub(/^[ \t]+|[ \t]+$/, "", l)
        if (l == entry) hit = i
      }
      from = hit; to = hit
      if (line[from - 1] ~ /^[ \t]*#/) from--
      # an emptied `patches = [ ... ];` goes too
      if (line[from - 1] ~ /^[ \t]*patches = \[[ \t]*$/ && line[to + 1] ~ /^[ \t]*\];[ \t]*$/) { from--; to++ }
      for (i = 1; i <= NR; i++) if (i < from || i > to) print line[i]
    }
  ' "${files[0]}" >"${files[0]}.tmp" && mv "${files[0]}.tmp" "${files[0]}"
  if grep -qF -- "\"$url\"" "${files[0]}"; then
    echo "::error::couldn't remove $url from ${files[0]}, remove it by hand"
    return 1
  fi
}

reset_tree() {
  git checkout -- .tack modules
  git clean -fdq -- .tack
}

# One commit per group; a failing group doesn't block the rest.
failed=()
for group in $groups; do
  echo "::group::Update $group"
  log="$tmp/update-$group.log"
  git show HEAD:.tack/pins.toml >"$tmp/before.toml"

  if ! nix run .#write-lock -- "$group" 2>&1 | tee "$log"; then
    echo "::error::tack update failed for group $group"
    failed+=("$group")
    reset_tree
    echo "::endgroup::"
    continue
  fi

  mapfile -t dropped < <(comm -23 <(patches_in "$tmp/before.toml") <(patches_in "$PWD/.tack/pins.toml"))
  for url in "${dropped[@]}"; do
    if ! drop_patch "$url"; then
      failed+=("$group")
      reset_tree
      echo "::endgroup::"
      continue 2
    fi
  done

  # Patches tack kept but that need a human: closed, changed, or merged but not in the pin yet.
  grep -E "closed without merging|changed since you vendored|merged, but|merged, tack can't tell" "$log" |
    while read -r line; do echo "::warning::$group: $line"; done || true

  if [ -n "$(git status --porcelain -- .tack modules)" ]; then
    UPDATES=$(grep -E -- "->" "$log" || echo "Updated $group pins")
    if [ "${#dropped[@]}" -gt 0 ]; then
      UPDATES+=$'\n\nDropped landed patches:\n'$(printf -- '- %s\n' "${dropped[@]}")
    fi
    git add -A .tack modules
    git commit -m "chore(deps): update $group inputs" -m "$UPDATES"
  fi
  echo "::endgroup::"
done

# Run after the updates so a new tack pin writes its own resolver.
echo "::group::Refresh tack resolver"
if ! nix run .#tack -- init --resolver; then
  echo "::error::tack init --resolver failed"
  failed+=("resolver")
elif ! git diff --quiet -- .tack/default.nix; then
  if nix-build .tack -A _patched --no-out-link && nix eval .#nixosConfigurations --apply builtins.attrNames >/dev/null; then
    git add .tack/default.nix
    git commit -m "chore(deps): refresh tack resolver"
  else
    echo "::error::the refreshed tack resolver doesn't evaluate"
    failed+=("resolver")
    git checkout -- .tack/default.nix
  fi
fi
echo "::endgroup::"

# Reported after the push, so the groups that did update still land.
echo "failed=${failed[*]}" >>"$GITHUB_OUTPUT"
