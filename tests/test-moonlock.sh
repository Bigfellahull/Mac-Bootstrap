#!/usr/bin/env bash

set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bootstrap/moonlock.sh
source "$ROOT/bootstrap/moonlock.sh"

test_directory="$(mktemp -d "${TMPDIR:-/tmp}/mac-bootstrap-moonlock-test.XXXXXX")"
trap 'rm -rf "$test_directory"' EXIT
export HOME="$test_directory/home"
export TMPDIR="$test_directory/tmp"
moonlock_applications="$test_directory/Applications"
mkdir -p "$HOME" "$TMPDIR" "$moonlock_applications"
log="$test_directory/log"
failure=

curl() {
  echo download >>"$log"
  [[ "$failure" != download ]]
}
hdiutil() {
  echo "$1" >>"$log"
  if [[ "$1" == attach ]]; then
    while [[ "$1" != -mountpoint ]]; do shift; done
    mkdir -p "$2/Moonlock.app/Contents"
    touch "$2/Moonlock.app/Contents/Info.plist"
  fi
}
codesign() {
  [[ "$1 $2 $3 $4" == '--verify --deep --strict -R' &&
     "$5" == '=anchor apple generic and identifier "com.macpaw.moonlock" and certificate leaf[subject.OU] = "S8EX82NJP6" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' ]] || return 1
  echo signature >>"$log"
  [[ "$failure" != signature ]]
}
spctl() {
  echo gatekeeper >>"$log"
  [[ "$failure" != gatekeeper ]]
}
ditto() {
  echo copy >>"$log"
  [[ "$failure" != copy ]] || return 1
  cp -R "$1" "$2"
}
fail() { printf 'not ok: %s\n' "$*" >&2; exit 1; }

for failure in download signature gatekeeper copy; do
  : >"$log"
  # Keep errexit active inside the installer, even though its status is tested.
  if bash -Eeuo pipefail -c "$(declare -f); $(declare -p moonlock_url moonlock_applications log failure); install_moonlock" >/dev/null 2>&1; then
    fail "$failure failure was ignored"
  fi
  [[ ! -e "$moonlock_applications/Moonlock.app" ]] || fail 'failed install left an app'
  [[ -z "$(ls -A "$TMPDIR")" ]] || fail 'temporary download was not cleaned up'
  [[ -z "$(ls -A "$moonlock_applications")" ]] || fail 'staging directory was not cleaned up'
  if [[ "$failure" != download ]]; then
    grep -qx detach "$log" || fail 'mounted image was not detached'
  fi
done

failure=
: >"$log"
install_moonlock
[[ "$(cat "$log")" == $'download\nattach\nsignature\ngatekeeper\ncopy\ndetach' ]] \
  || fail 'installation did not verify before copying and detach afterward'
: >"$log"
install_moonlock
[[ "$(cat "$log")" == $'signature\ngatekeeper' ]] || fail 'repeat apply downloaded or modified an existing app'
mkdir -p "$HOME/Applications"
mv "$moonlock_applications/Moonlock.app" "$HOME/Applications/"
: >"$log"
install_moonlock
[[ "$(cat "$log")" == $'signature\ngatekeeper' ]] || fail 'user installation was not preserved'

mkdir "$moonlock_applications/Moonlock.app"
if (install_moonlock); then fail 'empty app accepted'; fi
rmdir "$moonlock_applications/Moonlock.app"
ln -s "$HOME/Applications/Moonlock.app" "$moonlock_applications/Moonlock.app"
if (moonlock_installed); then fail 'symlinked app accepted'; fi
[[ -L "$moonlock_applications/Moonlock.app" ]] || fail 'invalid app was replaced'

printf 'ok: Moonlock installation, verification, failure cleanup and repeat apply\n'
