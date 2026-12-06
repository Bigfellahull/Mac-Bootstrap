#!/usr/bin/env bash

set -Eeuo pipefail

# shellcheck source=bootstrap/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

moonlock_url='https://dl.devmate.com/com.macpaw.moonlock/Moonlock.dmg'
moonlock_applications=/Applications

verify_moonlock_bundle() {
  local bundle="$1"
  [[ -d "$bundle" && ! -L "$bundle" && -f "$bundle/Contents/Info.plist" ]] &&
    codesign --verify --deep --strict \
      -R '=anchor apple generic and identifier "com.macpaw.moonlock" and certificate leaf[subject.OU] = "S8EX82NJP6" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$bundle" &&
    spctl --assess --type execute "$bundle"
}

moonlock_installed() {
  local bundle found=1
  for bundle in "$moonlock_applications/Moonlock.app" "$HOME/Applications/Moonlock.app"; do
    if [[ -e "$bundle" || -L "$bundle" ]]; then
      verify_moonlock_bundle "$bundle" || die "Invalid Moonlock installation at $bundle. Review it before continuing."
      found=0
    fi
  done
  return "$found"
}

install_moonlock() (
  temporary_directory=
  mount_directory=
  staging_directory=
  mounted=0

  if moonlock_installed; then
    info "Moonlock is already installed; use its in-app updater for updates."
    return 0
  fi
  [[ ! -e "$moonlock_applications/Moonlock.app" && ! -L "$moonlock_applications/Moonlock.app" ]] \
    || die "Moonlock destination already exists; review it before installing."
  [[ -w "$moonlock_applications" ]] \
    || die "Applications is not writable; install Moonlock from https://macpaw.com/download/moonlock and rerun bootstrap."

  temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/mac-bootstrap-moonlock.XXXXXX")"
  # Invoked by the EXIT trap.
  # shellcheck disable=SC2329
  cleanup_moonlock() {
    if [[ "$mounted" == 1 ]]; then
      hdiutil detach "$mount_directory" -quiet || warn "Could not detach Moonlock disk image: $mount_directory"
    fi
    [[ -z "$staging_directory" ]] || rm -rf "$staging_directory"
    rm -rf "$temporary_directory"
  }
  trap cleanup_moonlock EXIT
  mount_directory="$temporary_directory/mount"
  mkdir "$mount_directory"

  info "Downloading Moonlock from MacPaw"
  curl --fail --location --show-error --silent --proto '=https' --proto-redir '=https' \
    --output "$temporary_directory/Moonlock.dmg" "$moonlock_url"
  hdiutil attach "$temporary_directory/Moonlock.dmg" -readonly -nobrowse \
    -mountpoint "$mount_directory" -quiet
  mounted=1
  verify_moonlock_bundle "$mount_directory/Moonlock.app" || die "Moonlock download failed verification."

  staging_directory="$(mktemp -d "$moonlock_applications/.moonlock-install.XXXXXX")"
  ditto "$mount_directory/Moonlock.app" "$staging_directory/Moonlock.app"
  # Never merge with or overwrite an application installed concurrently.
  mv -n "$staging_directory/Moonlock.app" "$moonlock_applications/"
  [[ ! -e "$staging_directory/Moonlock.app" ]] || die "Moonlock destination changed during installation."
  info "Moonlock installed. Open it to activate your licence and grant required permissions."
)

main() {
  local command="$1"
  local profile="$2"

  load_profile "$profile"
  case "$command" in
    plan)
      printf '\nMoonlock: official MacPaw disk image (%s)\n' "$moonlock_url"
      printf 'Install if absent; activation, permissions and updates remain in the app.\n'
      ;;
    apply)
      require_macos
      install_moonlock
      ;;
    verify)
      require_macos
      moonlock_installed || die "Moonlock is missing; rerun bin/mac apply $profile."
      ;;
    *) die "Unknown Moonlock command: $command" ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
