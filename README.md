# mac-bootstrap

`mac-bootstrap` installs and verifies the durable macOS layer used by the
MacBook Air, personal Mac mini and work Mac mini. It is designed for Macs set
up as new machines rather than restored from a Time Machine system image.

Project repositories, SDKs, databases and AI coding CLIs do not live here.
General development belongs in the disposable Ubuntu machines managed by
`dev-machine`. Windows-specific builds and applications use the work mini's
separately commissioned Parallels VM; see [Windows development](docs/windows-development.md).

## Start here

Follow the [end-to-end setup guide](docs/setup.md). It is the single ordered
route from new Macs to working Ubuntu VMs, tools, certificates and Air clients.
Every command block names its machine. Start with the personal mini, repeat for
work, then connect the Air; Air application installation can run earlier.

| Document | Use it for |
|---|---|
| [Step-by-step setup](docs/setup.md) | Initial installation or resuming an unfinished setup |
| [Acceptance checklist](docs/commissioning.md) | Confirming the completed setup works |
| Topic references below | Options, troubleshooting and maintenance |

`apply` finishing successfully does not mean commissioning is complete.

## Profiles

### Air

The Air receives the common applications plus:

- Alcove
- Backdrop
- ChatGPT
- CleanShot X
- Discord
- Dropover
- Fastmail
- Rex
- Claude Desktop
- Grok Build
- 1Password for Safari
- Google Drive
- Keynote, Numbers and Pages
- Linear
- Microsoft Teams
- Rectangle
- SideNotes
- [Mountain Duck](docs/mountain-duck.md) for VM files in Finder
- TablePlus
- Windows App
- Zed

### Personal mini

The personal mini receives the common applications plus CleanMyMac CLI and
OrbStack and Tart (`openai/tools/tart`). Support for an SSH-forwarded OrbStack Docker API
bridge is available but disabled until a personal workload needs it. It also
receives `mkcert` for commissioning a
profile-specific local development CA and reusable VM server certificate.

### Work mini

The work mini receives the common applications, CleanMyMac CLI, OneDrive,
OrbStack and Parallels Desktop.
It can opt into an SSH-forwarded OrbStack Docker API bridge for
development processes that need direct API access from the Ubuntu VM. It also
receives `mkcert` for its own local development TLS authority.

OneDrive sign-in, sync selection and macOS File Sharing remain manual. See
[OneDrive access from the Air](docs/onedrive.md) for setup and verification.

### Common applications

Every Mac receives:

- 1Password and 1Password CLI (`op`)
- CleanMyMac
- [Moonlock](https://macpaw.com/download/moonlock)
- Tailscale
- Starship, bat, fd, fzf, ripgrep and zoxide
- zsh-autosuggestions and zsh-syntax-highlighting

Moonlock is installed from MacPaw’s official disk image after code-signature
and Gatekeeper checks. Existing installations in `/Applications` or
`~/Applications` are preserved; use Moonlock’s in-app updater for updates.
Installing a new copy requires write access to `/Applications`; otherwise,
install it from the link above and rerun bootstrap.

Authentication, subscription activation, privacy permissions and network
extension approval remain interactive.

## First use

Install Apple's Command Line Tools before cloning this repository:

```bash
xcode-select --install
```

Install Homebrew from its official instructions at <https://brew.sh>. Both are
explicit prerequisites; bootstrap checks for them rather than installing them.
Run bootstrap as the normal macOS user, not with `sudo`. Homebrew cask package
installers may still request administrator approval during installation.

Then run the appropriate profile:

```bash
bin/mac plan air
bin/mac apply air
```

Complete the remaining numbered steps in the [setup guide](docs/setup.md), then run:

```bash
bin/mac verify air
```

Use `personal-mini` or `work-mini` on the minis. If the App Store is not ready,
apply the Homebrew applications first and return to the App Store applications
later:

```bash
bin/mac apply air --skip-app-store
bin/mac verify air --skip-app-store
```

`apply` shows Homebrew command output as installation runs, followed by shell and profile
configuration messages and Mac App Store installation output where applicable.
There is no overall progress percentage; individual installers may pause or
request administrator approval.

`plan` is read-only. `apply` installs missing applications and updates managed
shell and profile configuration. It does not uninstall applications or request bundle cleanup;
Homebrew can still perform its normal dependency and cache maintenance.
`verify` reports missing state without changing it. None of these commands copies user data. Before
commissioning, missing Air SSH settings, mini TLS state and an opted-in bridge can
cause verification to fail. `--skip-app-store` skips only App Store checks; rerun
without it after completing those installations.

## Boundaries

- Air: graphical client applications, SSH, Tailscale, Zed, Rex, Starship and
  1Password CLI and focused command-line shell tools.
- Minis: Tailscale, Remote Login, OrbStack, 1Password CLI, CleanMyMac CLI and the shared shell tools.
- Either mini, optionally: an SSH-forwarded OrbStack Docker API bridge, commissioned with a
  dedicated VM key.
- Work mini: Parallels is independent of OrbStack provisioning.
- Minis: separate local development CAs; CA private keys never leave their
  issuing hosts.
- Ubuntu: source code, runtimes, developer CLIs and database clients.
- OrbStack Docker: profile- and project-scoped database containers.
- Credentials: entered interactively and never committed.

Homebrew development formulae, Docker Desktop, Colima, local PostgreSQL and
Redis services, full Xcode and host language runtimes are outside every profile.

## Air SSH routing

The Air uses the same `work-dev` and `personal-dev` SSH aliases on the LAN and
away. This repository manages routing through each mini over Tailscale to its
Ubuntu machine. Rex, Zed and OpenSSH use those aliases.

Supply the minis' full Tailscale DNS names and macOS/Linux usernames in
`~/.config/mac-bootstrap/ssh-air.tsv`, using `config/ssh/air.tsv.example` as a
template. Bootstrap installs the SSH routes when these local settings exist;
verification reports missing setup. Keys, authorisation and host trust remain
explicit commissioning steps. See [Air SSH access](docs/remote-access.md).

See [transferring files to development VMs](docs/remote-access.md#transferring-files-to-development-vms) for screenshots and longer-lived inputs.

## OrbStack build cache

On a mini with OrbStack running, preview the local build cache policy for its
profile. Use the second command only during a maintenance window. Applying
a change restarts Docker and interrupts running containers.

```bash
bin/mac build-cache personal-mini
bin/mac build-cache personal-mini --apply
docker buildx inspect orbstack
```

Use `work-mini` on the work host. Normal profile setup never applies this
policy. The command requires `jq` and an existing OrbStack engine configuration.
It replaces `builder.gc`, saves a private copy of the previous configuration
alongside the original and preserves other settings. An unchanged policy
skips the restart. To roll back, restore the previous settings through
`orb config docker` during a maintenance window.

| Profile | Cache reserve | Target |
| --- | ---: | ---: |
| Personal mini | 5 GiB | 10 GiB |
| Work mini | 10 GiB | 25 GiB |

BuildKit first considers cache unused for 14 days above the reserve, then
applies size pressure. These are periodic collection targets. Active builds
and layers shared with images can affect reported usage. Override the
positive integers `CACHE_RESERVE_GB`, `CACHE_TARGET_GB` and `CACHE_STALE_DAYS`
for both preview and apply. The reserve must be below the target. Monitor
usage with `docker system df` and `docker buildx du --format=pretty`.

## OrbStack Docker API bridge

An opted-in work or personal VM can reach the Mac's user-owned OrbStack socket through an encrypted
SSH Unix-socket forward. This does not install a Docker daemon in Ubuntu or
expose a Docker TCP port. Ordinary linked `docker` and `docker compose` commands
do not need the bridge; it is for processes that consume the Docker API
directly.

The host bootstrap verifies the OrbStack socket and a restricted SSH
authorization. Key creation, host-key verification and authorization remain
commissioning steps, while the tunnel service belongs to `dev-machine`. See
[`docs/orbstack-docker-api.md`](docs/orbstack-docker-api.md).

## Local development TLS

Each mini can create and trust a profile-specific `mkcert` CA, issue a reusable
certificate for `localhost` and `*.dev.localhost`, and export only the material
needed by its matching Ubuntu VM. CA creation and trust remain explicit
commissioning actions. Projects consume the VM's stable PEM or PFX paths from
command-scoped wrappers; they do not establish trust themselves. See
[`docs/local-dev-tls.md`](docs/local-dev-tls.md).

## macOS settings

The bootstrap manages only explicitly declared macOS settings. All profiles manage a shared Starship prompt, zsh
completion, autosuggestions, syntax highlighting, fzf and zoxide for local
and SSH zsh sessions. Apply creates `~/.cache` and `~/.cache/starship` with
mode `755` when missing, ensures owner access, and removes group/other write
permissions from these directories. Stricter existing permissions and all cache
contents are preserved; verification checks the directory permissions. Symlinked
or differently owned cache directories require manual review.
Ubuntu Bash prompt configuration belongs to `dev-machine`. Dock,
Finder, keyboard, trackpad, screenshot, power and Remote Login settings remain
operator-controlled as
described in [`docs/settings.md`](docs/settings.md).

## Documentation

- [End-to-end setup](docs/setup.md)

- [Architecture](docs/architecture.md)
- [Commissioning](docs/commissioning.md)
- [Windows development in Parallels](docs/windows-development.md)
- [Air SSH access](docs/remote-access.md)
- [TablePlus database access](docs/tableplus.md)
- [OneDrive access from the Air](docs/onedrive.md)
- [Local development TLS](docs/local-dev-tls.md)
- [OrbStack Docker API bridge](docs/orbstack-docker-api.md)
- [macOS settings policy](docs/settings.md)
