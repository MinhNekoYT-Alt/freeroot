# Freeroot Installer

## Overview

Freeroot is a Linux-distro-independent shell launcher for running an Ubuntu userspace environment with Proot. The host can use any Linux distribution; the guest is Ubuntu 22.04 LTS or Ubuntu 24.04 LTS. Each release is installed in its own directory, so both root filesystems can be kept on the same device.

## Prerequisites

- Bash shell
- Internet connection
- Bash, `tar`, `mktemp`, `find`, and standard file utilities
- Either `curl` or `wget` for downloads
- Either `sha256sum` or `shasum` for archive verification
- Supported CPU architectures: `x86_64` (amd64), `aarch64` (arm64), and 32-bit ARMv7 (`armhf`)
- Enough free storage to download and extract Ubuntu Base
- A Linux kernel that permits Proot's process tracing (`ptrace`)

## Installation

Clone the repository and enter its directory:

```sh
git clone https://github.com/MinhNekoYT-Alt/freeroot.git
cd freeroot
```

Make the launcher executable and run it:

```sh
chmod +x freeroot.sh
./freeroot.sh
```

Choose `1` for Ubuntu 22.04 or `2` for Ubuntu 24.04. On the first run, the script uses `curl` or `wget` to download the matching official Ubuntu Base archive and verifies it against a pinned SHA256 checksum sourced from Ubuntu's published checksum list. It can calculate the hash with `sha256sum` or `shasum`. The archive is then extracted to `ubuntu-22.04/` or `ubuntu-24.04/`. Later runs reuse the installed root filesystem. The launcher uses the Proot binary matching the host architecture directly, so an outdated copied Proot binary inside an existing rootfs is not used. It checks that the bundled Proot can execute and performs a small guest-process preflight before opening the shell. Type `exit` inside Ubuntu to leave the environment.

To reinstall a version, back up any files you need and remove only its corresponding directory (`ubuntu-22.04/` or `ubuntu-24.04/`) before running the launcher again. New installs are staged separately and moved into place only after download verification and extraction succeed, so an interrupted install can be retried without manually clearing a partial rootfs. Rootfs metadata also records the Ubuntu release and architecture; incompatible existing installations are rejected without deleting user data.

## Supported Architectures

- `x86_64` (amd64), using `proot-amd64`
- `aarch64` (arm64), using `proot-aarch64`
- 32-bit ARMv7 (`armhf`), using `proot-armv7`

The repository also includes `proot-x86_64`, an alternate x86-64 Proot binary from the Foxytoux-based upstream repository. Ubuntu Base does not provide an `i386` root filesystem for these releases, so 32-bit x86 is not supported.

Freeroot does not depend on a particular host package manager, GNU-only downloader, or GNU-only hash command. Minimal installations may need Bash and the listed utilities installed first. This does not mean every Linux environment is guaranteed to work: containers, hardened kernels, or security policies that block `ptrace` can prevent Proot from launching, and the host CPU must match one of the bundled Proot binaries above. Proot is a userspace environment, not a virtual machine.

## License

Freeroot is released under the MIT License. See [LICENSE](LICENSE) for license and third-party notices.

## Credits

The Proot launcher approach is based on [foxytouxxx/freeroot](https://github.com/foxytouxxx/freeroot) and [Mytai20100/freeroot](https://github.com/Mytai20100/freeroot). The `proot-amd64`, `proot-aarch64`, and `proot-armv7` binaries are redistributed from [Mytai20100/freeroot](https://github.com/Mytai20100/freeroot). The alternate `proot-x86_64` binary is from [foxytouxxx/freeroot](https://github.com/foxytouxxx/freeroot).

## Note

Proot provides a root-like userspace environment; it does not grant root privileges on the host operating system. The guest uses public DNS resolvers configured in its own `resolv.conf`; the host resolver file is not mounted over it. This project is intended for learning and experimentation. Use it at your own risk and keep backups of important data.
