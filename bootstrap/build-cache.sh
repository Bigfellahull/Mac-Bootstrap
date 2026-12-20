#!/usr/bin/env bash
# Explicit opt-in. OrbStack restarts Docker when its editor changes this file.
set -Eeuo pipefail
umask 077

config="$HOME/.orbstack/config/docker.json"

# OrbStack invokes this script as the editor. Only replace the file we inspected.
if [[ -n "${MAC_CACHE_EDIT_DIR:-}" ]]; then
  [[ $# == 1 && "$1" == "$config" && ! -L "$config" && -O "$config" ]]
  cmp -s "$config" "$MAC_CACHE_EDIT_DIR/original"
  mv "$MAC_CACHE_EDIT_DIR/candidate" "$config"
  exit 0
fi

# shellcheck source=bootstrap/lib.sh
source "$(dirname "$0")/lib.sh"

[[ $# -ge 1 && $# -le 2 && ( $# == 1 || "$2" == --apply ) ]] \
  || die 'Usage: bin/mac build-cache personal-mini|work-mini [--apply]'
load_profile "$1"
[[ "$MAC_PROFILE_KIND" == mini ]] || die 'Build cache settings require a mini profile.'
command -v jq >/dev/null || die 'jq is required.'
path_has_no_symlinked_home_components "$config" && [[ -f "$config" && -O "$config" ]] \
  || die 'Expected an existing, owned OrbStack configuration with no links.'

floor=${CACHE_RESERVE_GB:-$MAC_CACHE_RESERVE_GB}
limit=${CACHE_TARGET_GB:-$MAC_CACHE_TARGET_GB}
days=${CACHE_STALE_DAYS:-14}
for value in "$floor" "$limit" "$days"; do
  [[ "$value" =~ ^[1-9][0-9]{0,3}$ ]] || die 'Use positive integers up to 9999.'
done
(( floor < limit )) || die 'Cache reserve must be smaller than the target.'

policy=$(jq -n --arg floor "${floor}GB" --arg limit "${limit}GB" --arg age "unused-for=$((days * 24))h" '
  {enabled:true,policy:[
    {all:true,filter:[$age],reservedSpace:$floor},
    {all:true,reservedSpace:$floor,maxUsedSpace:$limit}
  ]}')
jq -es 'length == 1 and (.[0]|type == "object") and ((.[0].builder // {})|type == "object")' "$config" >/dev/null \
  || die 'Invalid Docker configuration.'
if jq -e --argjson policy "$policy" '.builder.gc == $policy' "$config" >/dev/null; then
  info 'Build cache policy already current.'
  exit 0
fi
info "Replace builder.gc for $1: ${floor} GB reserve, ${limit} GB target, ${days} days stale."
[[ "${2:-}" == --apply ]] || { info 'Preview only. Applying restarts Docker.'; exit 0; }
require_macos
command -v orb >/dev/null || die 'OrbStack is required.'
temp=$(mktemp -d "$(dirname "$config")/cache-edit.XXXXXXXX")
trap 'rm -f "$temp/original" "$temp/candidate"; rmdir "$temp"' EXIT
cp "$config" "$temp/original"
jq -e --argjson policy "$policy" '.builder.gc = $policy' "$temp/original" >"$temp/candidate"
backup=$(mktemp "$(dirname "$config")/before-cache.XXXXXXXX")
cat "$temp/original" >"$backup"
info "Previous configuration saved in $backup"
MAC_CACHE_EDIT_DIR="$temp" EDITOR="$0" VISUAL="$0" orb config docker
jq -e --argjson policy "$policy" '.builder.gc == $policy' "$config" >/dev/null || die 'Policy was not applied.'
