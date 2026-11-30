# LinuxHint OS Desktop

An image-based, unbreakable Linux desktop for people and small offices moving from Windows or Mac, from the [LinuxHint](https://linuxhint.com) team.

- **Familiar:** KDE Plasma 6, a layout Windows and Mac users recognise in the first minute.
- **Unbreakable:** the whole OS is one signed container image. Updates are atomic and roll back automatically if a boot fails.
- **Every app:** Flatpak for apps, Homebrew for CLI tools, Distrobox for anything else.
- **Old hardware welcome:** classic printer and scanner drivers are built in.
- **Friendly help:** a welcome tour, an Updates app, and the `lh` command for those who like a terminal.

Status: early development, not ready for daily use. See [PROGRESS.md](PROGRESS.md).

## How it is built

`Containerfile` defines the OS on top of Fedora Kinoite. GitHub Actions builds it for x86_64 and aarch64, publishes it to `ghcr.io/linuxhint/linuxhint-os` and signs it with cosign (`cosign.pub`).

```sh
cosign verify --key cosign.pub ghcr.io/linuxhint/linuxhint-os:stable
```

## Docs

- [docs/TESTING.md](docs/TESTING.md): run it in a VM, install it from the live ISO
- [docs/DECISIONS.md](docs/DECISIONS.md): why things are the way they are
- [docs/BRANDING.md](docs/BRANDING.md) and [docs/WELCOME.md](docs/WELCOME.md): look, layouts, welcome flow
- [docs/ROADMAP.md](docs/ROADMAP.md)

LinuxHint OS is built on Fedora Linux but is not affiliated with or endorsed by the Fedora Project or Red Hat.
