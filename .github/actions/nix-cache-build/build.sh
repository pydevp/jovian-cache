#!/usr/bin/env bash
# The nix-cache-build action's build step: list the derivations Nix will have to build (not
# substitute), build with --keep-going, then write the outputs of those that got built to
# $RUNNER_TEMP/dlpipe-built-paths. Always exits 0; the status goes to the step's outputs.
set -uo pipefail
nix=(nix --extra-experimental-features 'nix-command flakes')
read -r -a installables <<< "$INSTALLABLES"
read -r -a args <<< "$BUILD_ARGS"
if [ "$INSTALL_NIX" != "true" ] && [ -n "$CACHE_URL" ]; then
  args+=(--option extra-substituters "$CACHE_URL" --option extra-trusted-public-keys "$CACHE_KEY")
fi
list="$RUNNER_TEMP/dlpipe-built-paths"
: > "$list"
out() { echo "$1=$2" >> "$GITHUB_OUTPUT"; }

# "these N derivations will be built:" / "this derivation will be built:", then one indented
# .drv per line, until the next header ("will be fetched").
plan=$("${nix[@]}" build --dry-run "${installables[@]}" "${args[@]}" 2>&1)
status=$?
if [ $status -ne 0 ]; then
  echo "$plan"
  out status $status
  out built 0
  exit 0
fi
mapfile -t drvs < <(awk '/will be built:$/ {b=1; next} /:$/ {b=0} b && $1 ~ /\.drv$/ {print $1}' <<< "$plan")
echo "${#drvs[@]} derivations to build"

paths=$("${nix[@]}" build "${installables[@]}" "${args[@]}" --keep-going --print-build-logs --no-link --print-out-paths)
status=$?
out status $status
[ $status -eq 0 ] && out out-paths "$(tr '\n' ' ' <<< "$paths")"

# Outputs of the planned derivations that now exist (a --keep-going failure leaves some out).
if [ ${#drvs[@]} -gt 0 ]; then
  nix-store --query --outputs "${drvs[@]}" | while read -r p; do
    [ -e "$p" ] && echo "$p"
  done > "$list"
fi
n=$(wc -l < "$list")
echo "$n paths built"
out built "$n"
