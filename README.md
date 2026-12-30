English | [Français](README.fr.md)

# MilvagoOS, an immutable Debian desktop for browser-and-AI work

> **Beta.** Everything in MilvagoOS is beta: it works in our tests (virtual machines), it is not
> ready for production fleets, and it will have rough edges. See [Status and known limits](#status-and-known-limits).

**Immutable workstation operating system, focused on the browser, AI and security**, based on
Debian 13 (trixie).
A minimal Wayland desktop with a frosted-glass look, where AI assistants (Claude, ChatGPT, Gemini, Mistral Vibe)
are first-class citizens, and where everything that is not essential is absent or optional.
Local accounts or Microsoft Entra ID work accounts.

![MilvagoOS desktop](docs/desktop.png)

## Principles

- **Minimal attack surface**: no X server, no `sudo`, no SSH; no display manager, except greetd
  for work accounts. Printing, Bluetooth, VPN, office software and messengers are not in the base:
  they are install options. Every package in the base is justified in
  [`config/package-lists/milvagoos.list.chroot`](config/package-lists/milvagoos.list.chroot).
- **No browser and no assistant in the ISO**: the installer downloads them from their vendors,
  from signed repositories whose keys are checked against fingerprints pinned at build time, except
  Mistral's: Vibe has no repository (its package is checked against the SHA-512 of Mistral's update
  feed) and the Vibe CLI comes from PyPI. The few
  third-party components shipped (rtk, Himmelblau, the work-account login screen) are pinned by
  SHA-256 hash or by commit, and built outside the image.
- **Sealed system**: read-only system image verified by dm-verity, two A/B slots for atomic
  updates with automatic rollback.
- **Encrypted data**: in personal mode, the data partition is encrypted with the session password;
  in stateless mode, nothing is kept between two boots, except the settings the user chooses to keep.
- **Firewall closed for inbound traffic**: nothing can connect to the machine; optionally, all
  outbound traffic is forced through an HTTP gateway.

## Features

| Area | What is provided |
|---|---|
| Desktop | Wayfire (Wayland), menu bar at the top of the screen (Milvago symbol menu; Wi-Fi network, a click picks another), dock (in-house, [`dock/`](dock/), optional autohide; assistants wait there, none opens by itself; minimized windows wait right of a separator, a click brings them back), widgets (clock, calendar, system, security), light and dark themes |
| Glass | In-house Wayfire plugin: Debian's blur plus refraction and a highlight on the edges ([`glass/`](glass/)) |
| Graphics | 3D card if there is one, otherwise CPU rendering (VM without 3D, card too recent, VMware without acceleration): the desktop still starts |
| Assistants | Claude Desktop, ChatGPT (with Codex) and Mistral Vibe (the vendors' apps), Gemini (its own Chrome window), chosen at install time |
| Quick assistant | `Super+Space`: floating palette on the selection or the clipboard, engine of your choice (connected app, local Ollama or API key). The API key is held by a separate service (`milvagoos-ai`): session programs can have requests made, never read the key |
| Try without installing | "Try MilvagoOS" boot entry: the desktop straight from the media, nothing installed, nothing kept |
| Coding agents | rtk in every install: it shortens command output before the model reads it (Claude Code, Codex) |
| Updates | Daily, into the inactive slot; "Update ready" in the menu bar, history of what changed, rollback to the previous image (administrator password), which pauses updates for 7 days |
| Administrator | Root password chosen at install: approves system actions (rollback) and opens a rescue text console on `Ctrl+Alt+F2`; there is no `sudo` |
| Login | Single login and lock screen, FIDO2/U2F security keys (YubiKey...) instead of or in addition to the password |
| Work accounts | Sign in with a Microsoft Entra ID work address (Himmelblau), machine registration sealed by the TPM 2.0 chip |
| Stateless | "Keep these settings": language, keyboard and appearance, plus, as chosen, the quick assistant engine (never its API key), printers, Wi-Fi networks and VPN profiles |
| Privacy | Microphone / camera / screen sharing indicator in the menu bar |
| USB sticks and discs | USB sticks, memory cards, CDs and DVDs show in the file manager and open with a click, read and write; the machine's own disk stays hidden. No disc burning |
| Messengers | Telegram and Signal, each an install option, unticked by default; their messages show as bubbles in the look of the desktop |
| Languages | English, French, Spanish, Portuguese; keyboards with variants (`fr:bepo`, `us:intl`...) and a test screen |

![Symbol menu](docs/menu.png)

### Install options

Checkboxes in the graphical installer, or options of `milvagoos-install`. In the graphical
installer, printing, Bluetooth, VPN and ONLYOFFICE are checked by default.

| Option | Content |
|---|---|
| `--printing` | Printing and scanning (driverless network and USB devices) |
| `--office` | ONLYOFFICE Desktop Editors |
| `--telegram` | Telegram Desktop, from Debian's signed backports (older than Telegram's own build) |
| `--signal` | Signal Desktop, from Signal's signed repository; it is linked to the Signal app of a phone |
| `--remote` | Windows remote desktop and RemoteApp (FreeRDP), without clipboard or folder sharing |
| `--vpn` | WireGuard, OpenVPN, openconnect (Fortinet, Cisco AnyConnect, GlobalProtect, Ivanti) |
| `--screenshare` | Screen sharing in video conferences |
| `--bluetooth` | Bluetooth devices (otherwise the driver is blocked) |
| `--developer` | Developer mode: a Terminal, git and the chosen tools, inside an isolated box (`milvagoos-box`) that only sees `~/Dev`; the dock gets Terminal and VS Code. In the graphical installer, ticking the box opens the "Development tools" screen. See [Developer mode tools](#developer-mode-tools) |
| `--dev-tools LIST` | With `--developer`: these tools only, separated by commas (`""`: none). Without this option: all of them, except `docker` and `k3s` |
| `--nvidia` | With `--developer`: NVIDIA driver for Ollama with CUDA (automatic if a card is detected and Ollama is among the tools) |
| `--identity entra:DOMAIN` | Microsoft Entra ID work accounts: each person signs in with an address from the domain, no local account. Stateless, TPM 2.0 required, Internet at each person's first login. Not yet compatible with `--developer`. See [Work accounts](#work-accounts-microsoft-entra-id) |
| `--soft-keys` | With `--identity`, for a TPM that cannot hold the sign-in keys (often a VM's): kept on disk, encrypted by a secret only that TPM opens |
| `--name NAME` | Machine name on the network (default `milvagoos`) |
| `--proxy http://HOST:PORT`, `--no-proxy LIST` | Site HTTP proxy, for install downloads and for the installed system (announced to programs, not enforced) |
| `--network` | Reuses the network settings of the media (static address, DNS; Wi-Fi only in personal mode, where it is encrypted) |

Reserved for advanced install (command line, "Advanced install" boot entry): custom partitions,
`--ssh-key` (SSH server with key only) and `--gateway IP:PORT` (all traffic forced through a proxy,
the firewall blocks the rest). Full help: `milvagoos-install --help`.

With `--telegram` or `--signal`, new messages show as bubbles at the top right for about 8 seconds,
never on the locked screen. Other applications can use them too. Each messenger takes about 400 MB.

![Message bubbles, test messages](docs/messages.png)

![Installer](docs/installer.png)

### Developer mode tools

On the "Development tools" screen everything is ticked except k3s: untick what is not needed, and
pick the container engine from a list (Podman, Docker or none). The names in the first column are
the ones `--dev-tools` takes.

| Name | Content | Source |
|---|---|---|
| `code`, `vim`, `neovim` | Visual Studio Code, Vim, Neovim | Microsoft's signed repository; Debian |
| `c`, `python`, `go`, `rust`, `java` | gcc, gdb and cmake; venv, pip and pipx; Go; rustc and cargo; OpenJDK 21 | Debian |
| `node`, `dotnet` | Node.js 24 with npm; .NET 10 SDK | Signed repositories of NodeSource and Microsoft |
| `podman` or `docker` | The container engine, one of the two: Podman, with the `docker` and compose commands, or Docker's engine without root rights (rootless), with compose and buildx. Not Docker Desktop | Debian |
| `kubectl`, `helm`, `k9s` | Kubernetes clients | Signed repositories of Kubernetes and Helm; k9s: a file of its GitHub release and its SHA-256 sum |
| `k3s` | A local Kubernetes, a service of the system. Unticked by default | A file of its GitHub release and its SHA-256 sum |
| `opentofu`, `ansible`, `aws`, `azure`, `gcloud`, `gh` | OpenTofu, Ansible, AWS CLI, Azure CLI, Google Cloud CLI, GitHub CLI | Signed repositories of OpenTofu and Google; Debian for the others |
| `db` | Clients: psql, mariadb, redis-cli, sqlite3 | Debian |
| `shell` | tmux, ripgrep, fd, fzf, jq, htop, make | Debian |
| `aicli` | Claude Code, Codex, Vibe CLI: those of the chosen assistants | Anthropic's signed repository; OpenAI's ChatGPT package; PyPI for the Vibe CLI (no signature) |
| `ollama` | Local models | An archive of its GitHub release and its SHA-256 sum |

- **Sources**: the key of each signed repository is pinned by its fingerprint when the image is
  built, and only the packages named here are taken from it. A SHA-256 sum published next to a file
  catches a damaged download, not a tampered release.
- **Containers**: no system service and no administrator, the engine runs in a box of its own. A
  container gets only what the box already has (`~/Dev`). Published ports listen on the machine,
  the firewall keeps the network out. No control groups in the box: no memory or processor limit
  per container, and no Kubernetes in containers (kind). On a stateless machine, images and
  containers are gone at the next start, like everything else.
- **k3s**: the only tool outside the box, it runs as root. The box holds the credentials of the
  cluster's administrator: with k3s, whoever uses the box administers the machine. On a personal
  machine its data is encrypted with the files and it starts when the session opens; on a stateless
  machine it lives in memory (about 1 GB) and starts empty at each boot. Refused with `--gateway`.
- **Updates**: with the system image, like everything else.

## Work accounts (Microsoft Entra ID)

Chosen in the installer ("Accounts of this machine", then the company domain) or with
`--identity entra:DOMAIN`. The default stays a local account: work accounts are an option.

- **Who signs in**: anyone with an address in the company's Entra ID tenant, on MilvagoOS's own
  sign-in screen (greetd). There is no local account on such a machine, and no group filter yet.
- **How**: [Himmelblau](https://himmelblau-idm.org) (open-source Entra ID client) checks the password,
  the multi-factor code or the PIN with Entra ID. The lock screen asks for the same PIN or password.
  Each person's first sign-in needs the Internet; after that, the cache lets them sign in offline.
- **The machine**: registered in the tenant, its keys held by the TPM 2.0 chip. The registration
  and the sign-in cache live on a small partition (256 MiB), unlocked by a secret only that TPM
  opens: a disk moved to another machine, or a cleared TPM, means a new install.
- **Files**: the machine is stateless. Nothing a person does is kept between two starts; work
  files belong in the company's online storage. The quick assistant's API keys are erased at
  sign-out.
- **Administration**: system actions (rollback) and the rescue console use the administrator
  password chosen at install.
- **Virtual machines**: if the TPM cannot hold Himmelblau's keys (VMware's virtual TPM), the
  installer says so and offers `--soft-keys`: the keys are kept on the disk, encrypted by a secret
  sealed by the TPM. Without any TPM, work accounts are refused.
- **Not supported yet**: developer mode, limiting sign-in to some groups, Okta, Google Workspace or
  other OpenID Connect providers, device management (Intune manages only Ubuntu and RHEL).
  Automatic sign-in to Microsoft sites in Chrome (SSO) is left out on purpose.

## Screenshots

| | |
|---|---|
| ![Lock and sign-in screen](docs/login.png) | ![Welcome screen and dock](docs/welcome.png) |
| Sign-in | First session: welcome, widgets, dock |
| ![Minimized windows in the dock](docs/dock-minimized.png) | ![Quick assistant](docs/quick-assistant.png) |
| Minimized windows wait right of the separator | Quick assistant (Super+Space) |
| ![Light mode](docs/light.png) | ![Work-account sign-in](docs/work-signin.png) |
| Light mode | Sign-in with a work address (Entra ID) |
| ![Installer: accounts](docs/accounts.png) | ![Installer: Entra ID domain](docs/entra.png) |
| Installer: local account or company accounts | Installer: company domain and machine name |

## Requirements

| | Minimum | Note |
|---|---|---|
| **Disk** | **25 GB** | **48 GB in developer mode**, with or without the NVIDIA driver. The installer refuses a smaller disk. It uses 16 GB for the system (36 GB in developer mode: the image there exceeds 4 GB with every tool, and three images sit side by side during an update), the rest becomes the encrypted data partition: plan more to keep files, and much more for Ollama models. With work accounts, no data partition but a 256 MB partition for machine registration |
| Processor | x86-64 (amd64) | No ARM |
| Memory | 4 GB | Value tested in a VM; 8 GB recommended for the browser and assistants open together |
| Boot | BIOS or UEFI | Secure Boot supported (signed Debian bootloader) |
| Graphics card | None required | CPU rendering without 3D, slower |
| TPM | 2.0, for work accounts | Not needed otherwise |
| Network | Internet connection at install time | Chrome and the assistants are downloaded from their vendors; an HTTP proxy is accepted |
| Media | 1 GB USB stick | The ISO is about 800 MB |

## Build the ISO

Prerequisites: Docker (Linux, or Docker Desktop on Windows), privileged containers allowed
(live-build mounts filesystems and uses `chroot`), and Internet (Debian packages,
Himmelblau sources and Rust tools, rtk release).

```powershell
.\build.ps1
```

On Linux, the equivalent:

```bash
mkdir -p out
docker run --rm --privileged -v "$PWD:/src:ro" -v "$PWD/out:/out" -v milvagoos-work:/work debian:trixie bash /src/build.sh
```

Result: `out/milvagoos.iso` (hybrid ISO, USB stick or DVD, BIOS and UEFI with Secure Boot),
`out/milvagoos-source.iso` (sources of the Debian packages in the image, kernel included, several GB, which makes the
build longer), `out/gtkgreet-milvagoos-source.tar.xz` and `out/himmelblau-source.tar.xz` (sources of
the two GPL programs built outside Debian) and `out/SHA256SUMS`.

The Docker volume `milvagoos-work` keeps the package cache and what is compiled outside the image
between two builds: the glass plugin, the dock, the work-account login screen and Himmelblau. The first build
compiles Himmelblau (a Rust program): expect a quarter of an hour more; later builds reuse it
as long as its recipe does not change.

Language, keyboard, time zone, assistants, accounts and disk are chosen in the installer: nothing
to configure before the build.

## Test in a VM

[`vm.ps1`](vm.ps1) drives a KVM virtual machine (QEMU in a `milvagoos-vm` container) that stays
on between calls. Screenshots land in `out/`.

```powershell
.\vm.ps1 newdisk boot:iso wait:60 shot:installer
```

```powershell
.\vm.ps1 click:720x560 wait:2 shot:next
```

```powershell
.\vm.ps1 boot:disk wait:40 shot:installed
```

```powershell
.\vm.ps1 -Remove
```

Available boot sources: `iso`, `uefi-iso`, `installer`, `advanced`, `disk`, `uefi`,
`secure` (Secure Boot with the Microsoft keys). Before a boot, `tpm` adds a software TPM 2.0 chip
(to test work accounts) and `card:DEVICE` replaces the graphics card.
Full list of steps at the top of [`vm.sh`](vm.sh). KVM must be available to Docker (Linux,
or WSL2 with nested virtualization).

## Layout

```
build.ps1 / build.sh        ISO build in a debian:trixie container (live-build)
vm.ps1 / vm.sh              QEMU/KVM test bench
glass/                      glass plugin: patch of Wayfire's blur plugin
dock/                       the dock (C, GTK 3, gtk-layer-shell), built outside the image
identity/                   work accounts: login screen (gtkgreet patch) and Himmelblau
config/
  package-lists/            base packages
  hooks/normal/             image finishing (pinned keys, rtk, boot menu)
  includes.chroot/          files copied as is into the image
    usr/local/sbin/         installer, provisioning, A/B updates, unlock,
                            kept settings, work identity
    usr/local/bin/          session, compositor, login screen, settings, theme, widgets,
                            developer box
    usr/share/milvagoos/    theme, palette, translated strings, GRUB menu, brand,
                            list of the developer mode tools (devtools.sh)
    etc/                    nftables firewall, sysctl hardening, PAM, polkit, Chrome policies,
                            managed Claude Code settings
docs/                       README screenshots
```

## How it works, in brief

1. **Media boot**: the menu starts the graphical installer after 5 s
   (`milvagoos-installer`), the desktop to try without installing (`milvagoos-live`), or a root
   console for the advanced install.
2. **Install** (`milvagoos-install`): GPT disk (BIOS boot, EFI, 16 GiB system with two
   image slots, 36 GiB in developer mode, then encrypted data, or identity partition with work
   accounts), then `milvagoos-provision` installs Chrome, the chosen assistants and the developer
   mode tools from the vendors' repositories.
3. **Session, local account** (`milvagoos-session`): Wayfire starts from the console
   (`milvagoos-compositor`), `milvagoos-setup` shows the login screen; the password goes
   through the `milvagoos-unlock` service, the only root entry point reachable by the user, which
   also opens the encrypted partition.
4. **Session, work account**: greetd shows the login screen (`milvagoos-greeter`);
   Himmelblau checks the address, password, code or PIN with Entra ID, then greetd
   opens the session. Machine registration and the login cache are reopened at each
   boot from their partition (`milvagoos-identity`).
5. **Updates** (`milvagoos-update`, systemd timer): the updated image is built in
   the inactive slot and tried at the next boot; if the session does not confirm, GRUB
   goes back to the slot known to be healthy.

## Status and known limits

**MilvagoOS is in beta.** It is not a compliance product: it does not certify anything, and it
does not replace an organization's own decisions about which AI tools to allow.

- **Machines installed from beta 1 or beta 2 get no system updates**: a defect repaired since, but the
  repair cannot reach those machines by itself. Reinstall them from beta 3 or later; installing erases the disk.
- Tested in a virtual machine only: Wi-Fi, security keys, printers and the NVIDIA card
  remain to be validated on real hardware.
- Developer mode: checked in a virtual machine (QEMU/KVM) with Podman, Docker and k3s. Not tried:
  the NVIDIA driver on a real card, a system update with every tool installed (the size of the
  system partition comes from a calculation), the firewall with k3s seen from another machine.
- Messengers: checked in a virtual machine up to the code each app asks a phone to scan, and with
  test notifications; no real account signed in, no message or call tried. On a stateless machine
  the phone has to be linked again at every start. There is no "do not disturb" yet: a bubble can
  show while the screen is shared.
- The fingerprint of the sealed image lives on the same disk until there is a boot chain
  signed by a MilvagoOS key.
- Work accounts: machine registration is sealed to the TPM chip, not to the boot state
  (no PCR). Whoever has the whole machine and boots another system on it can use the
  registration, not the passwords. Not yet compatible with developer mode.
- The glass plugin is compiled for Debian's Wayfire version: rebuild the ISO when Debian
  changes it. `off` in `/etc/milvagoos/glass` makes all surfaces opaque.
- MilvagoOS's own files, rtk and Himmelblau only change with new install media
  (no signed apt package yet).
- Mistral Vibe: the package is checked against the SHA-512 of the same feed it comes from, which
  catches a damaged download, not a tampered release; the Vibe CLI from PyPI is checked by TLS only.
- Quick assistant: a session program cannot take the API key away, but it can have requests made
  on the person's account (and billed).
- Deliberately postponed decisions are marked in the code by `ponytail:` comments.

## License

The MilvagoOS code is under the [Apache 2.0 license](LICENSE), © 2026 Milvago AI, LLC.
Exceptions and third-party components are in [NOTICE](NOTICE): the glass patch is under MIT
([`glass/LICENSE`](glass/LICENSE)), the work-account login screen patch and Himmelblau
under GPL-3.0, rtk under Apache 2.0, the Inter font under SIL OFL.

The names **Milvago** and **MilvagoOS** and their logos are not covered by the license: the
usage rules and the steps to follow for a derivative are in [TRADEMARKS.md](TRADEMARKS.md).

The ISO bundles Debian packages that each keep their own license. The build also produces their
sources, `milvagoos-source.iso`, and those of the two GPL programs built here rather than by
Debian: `gtkgreet-milvagoos-source.tar.xz` (Debian's gtkgreet source package, the patch and its
recipe) and `himmelblau-source.tar.xz` (the pinned release, every Rust crate it is built from, and
its recipe). Publish all three with `milvagoos.iso` (GPL obligation).
