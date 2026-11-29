log=build-results/build-shared.log

# Missing if the step failed before planning finished.
touch build-results/to-build.txt

# Derivations whose builder failed. Lix prints "builder for '<drv>' failed";
# newer Nix prints "Cannot build '<drv>'." then "Reason: builder failed".
awk '
  /builder for .* failed/          { print }
  /Cannot build /                  { drv = $0 }
  /Reason: builder failed/ && drv  { print drv; drv = "" }
' "$log" | grep -aoE "/nix/store/[^']+\.drv" | sort -u > build-results/failed.txt || true

# Derivations that should have been built but have no output: they failed,
# a dependency failed, or the step timed out or was cancelled first.
: > build-results/not-built.txt
while IFS= read -r drv; do
  for out in $(nix-store --query --outputs "$drv" 2>/dev/null); do
    if [ ! -e "$out" ]; then
      echo "$drv" >> build-results/not-built.txt
      break
    fi
  done
done < build-results/to-build.txt

comm -23 build-results/not-built.txt build-results/failed.txt > build-results/unfinished.txt

name() { sed -E 's|^/nix/store/[a-z0-9]{32}-||; s|\.drv$||'; }

{
  echo "## ❌ Shared derivation build failed"
  echo
  echo "### Failed builds ($(wc -l < build-results/failed.txt))"
  echo
  echo '```text'
  name < build-results/failed.txt
  echo '```'
  echo
  echo "### Not built: dependency failed, timed out or cancelled ($(wc -l < build-results/unfinished.txt))"
  echo
  echo '```text'
  name < build-results/unfinished.txt
  echo '```'
  echo
  echo "### Last 100 log lines"
  echo
  echo '```text'
  tail -n 100 "$log" | tr -d '\000' || true
  echo '```'
} >> "$GITHUB_STEP_SUMMARY"

name < build-results/failed.txt | while IFS= read -r drv; do
  echo "::error title=Shared derivation build failed::$drv"
done

if [ -s build-results/unfinished.txt ]; then
  echo "::error title=Shared derivations not built::$(wc -l < build-results/unfinished.txt) derivations were not built (dependency failed, timed out or cancelled); see the job summary"
fi

