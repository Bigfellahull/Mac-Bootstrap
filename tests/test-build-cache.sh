#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin" "$HOME/.orbstack/config"
file="$HOME/.orbstack/config/docker.json"
printf '%s\n' '{"debug":false,"builder":{"other":"keep"}}' >"$file"
cat >"$tmp/bin/orb" <<'MOCK'
#!/bin/bash
set -eu
[[ "$*" == "config docker" ]]
echo edit >>"$HOME/calls"
"$EDITOR" "$HOME/.orbstack/config/docker.json"
MOCK
printf '#!/bin/bash\necho Darwin\n' >"$tmp/bin/uname"
chmod +x "$tmp/bin/orb" "$tmp/bin/uname"
policy() { "$root/bin/mac" build-cache "$@"; }
reject() { if policy "$@" >/dev/null 2>&1; then exit 1; fi; }

reject air --apply
reject work-mini --invalid
CACHE_TARGET_GB=1 reject personal-mini --apply
policy work-mini
[[ ! -e "$tmp/calls" ]]
policy personal-mini --apply
jq -e '.debug == false and .builder.other == "keep" and
  .builder.gc.policy[0].filter == ["unused-for=336h"] and
  .builder.gc.policy[1].reservedSpace == "5GB" and
  .builder.gc.policy[1].maxUsedSpace == "10GB"' "$file" >/dev/null
policy personal-mini --apply
[[ "$(cat "$tmp/calls")" == edit ]]
policy work-mini --apply
jq -e '.builder.gc.policy[1].maxUsedSpace == "25GB"' "$file" >/dev/null
CACHE_STALE_DAYS=7 CACHE_TARGET_GB=18 policy work-mini --apply
jq -e '.builder.gc.policy[0].filter == ["unused-for=168h"] and
  .builder.gc.policy[1].maxUsedSpace == "18GB"' "$file" >/dev/null
mv "$file" "$tmp/saved"
ln -s "$tmp/saved" "$file"
reject personal-mini --apply
rm "$file"
echo invalid >"$file"
reject personal-mini --apply
echo 'ok: build cache preview, profiles, overrides, merge, repeat apply and safety guards'
