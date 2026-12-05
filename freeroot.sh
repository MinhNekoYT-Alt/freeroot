#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_PATH="${BASH_SOURCE[0]}"
if [[ "$SCRIPT_PATH" != /* ]]; then SCRIPT_PATH="$PWD/$SCRIPT_PATH"; fi
REPO_DIR="${SCRIPT_PATH%/*}"
REPO_DIR="$(cd "$REPO_DIR" && pwd -P)"
RETRY_COUNT=3
WORK_DIR=""
STAGE_DIR=""

say_error() { printf 'Error: %s\n' "$*" >&2; }
cleanup() {
  if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then rm -rf -- "$WORK_DIR"; fi
  if [[ -n "$STAGE_DIR" && -d "$STAGE_DIR" ]]; then rm -rf -- "$STAGE_DIR"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ "$(uname -s)" != Linux ]]; then
  say_error 'Freeroot requires a Linux host kernel.'
  exit 1
fi

for required_command in tar mktemp find; do
  if ! command -v "$required_command" >/dev/null 2>&1; then
    say_error "Required command not found: $required_command"
    exit 1
  fi
done

if command -v curl >/dev/null 2>&1; then
  DOWNLOADER="curl"
elif command -v wget >/dev/null 2>&1; then
  DOWNLOADER="wget"
else
  say_error 'Install curl or wget to download a root filesystem.'
  exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
  HASH_TOOL="sha256sum"
elif command -v shasum >/dev/null 2>&1; then
  HASH_TOOL="shasum"
else
  say_error 'Install sha256sum or shasum to verify root filesystem downloads.'
  exit 1
fi

download_file() {
  local url="$1" output="$2" attempt
  for ((attempt = 1; attempt <= RETRY_COUNT; attempt++)); do
    rm -f -- "$output"
    if [[ "$DOWNLOADER" == curl ]]; then
      if curl --fail --location --silent --show-error --connect-timeout 20 "$url" --output "$output"; then
        return 0
      fi
    elif wget -O "$output" "$url"; then
      return 0
    fi
    if (( attempt < RETRY_COUNT )); then sleep 2; fi
  done
  return 1
}

case "$(uname -m)" in
  x86_64|amd64) PROOT_ARCH="amd64"; UBUNTU_ARCH="amd64"; DEBIAN_ARCH="amd64"; DEBIAN_ARTIFACT_ARCH="amd64" ;;
  aarch64|arm64) PROOT_ARCH="aarch64"; UBUNTU_ARCH="arm64"; DEBIAN_ARCH="arm64"; DEBIAN_ARTIFACT_ARCH="arm64v8" ;;
  armv7l|armv8l) PROOT_ARCH="armv7"; UBUNTU_ARCH="armhf"; DEBIAN_ARCH="armhf"; DEBIAN_ARTIFACT_ARCH="arm32v7" ;;
  *) say_error "Unsupported CPU architecture: $(uname -m). Supported: x86_64, aarch64, and 32-bit ARMv7."; exit 1 ;;
esac

PROOT_BIN="$REPO_DIR/proot-$PROOT_ARCH"
if [[ ! -f "$PROOT_BIN" || ! -x "$PROOT_BIN" ]]; then
  say_error "Missing executable Proot binary: $PROOT_BIN"
  exit 1
fi
if ! "$PROOT_BIN" --help >/dev/null 2>&1; then
  say_error "The bundled Proot binary cannot execute on this Linux host: $PROOT_BIN"
  exit 1
fi

printf '\nFreeroot - choose a Linux distribution\n'
printf '  1) Ubuntu 22.04 LTS\n'
printf '  2) Ubuntu 24.04 LTS\n'
printf '  3) Debian 12 (Bookworm)\n'
printf '  4) Debian 13 (Trixie)\n'
if ! read -r -p 'Choice [1-4]: ' choice; then
  say_error 'No choice was entered.'
  exit 2
fi

case "$choice" in
  1)
    DISTRO_ID="ubuntu"; DISTRO_NAME="Ubuntu"; DISTRO_VERSION="22.04"
    UBUNTU_RELEASE="22.04.5"; DISTRO_ARCH="$UBUNTU_ARCH"
    ROOTFS_DIR="$REPO_DIR/ubuntu-$DISTRO_VERSION"; EXPECTED_MARKER="$DISTRO_VERSION $DISTRO_ARCH"
    ARCHIVE_NAME="ubuntu-base-${UBUNTU_RELEASE}-base-${DISTRO_ARCH}.tar.gz"
    BASE_URL="https://cdimage.ubuntu.com/ubuntu-base/releases/$DISTRO_VERSION/release/$ARCHIVE_NAME"
    ARCHIVE_FORMAT="gz"
    case "$UBUNTU_RELEASE:$DISTRO_ARCH" in
      22.04.5:amd64) EXPECTED_CHECKSUM="242cd8898b33ea806ef5f13b1076ed7c76f9f989d18384452f7166692438ff1a" ;;
      22.04.5:arm64) EXPECTED_CHECKSUM="075d4abd2817a5023ab0a82f5cb314c5ec0aa64a9c0b40fd3154ca3bfdae979f" ;;
      22.04.5:armhf) EXPECTED_CHECKSUM="fd77cb0659326b75c08ce06b6b8649d2e13ef9a704a8e9212fec32cb97d42add" ;;
      *) say_error "No pinned Ubuntu Base checksum is available for $UBUNTU_RELEASE/$DISTRO_ARCH."; exit 1 ;;
    esac
    ;;
  2)
    DISTRO_ID="ubuntu"; DISTRO_NAME="Ubuntu"; DISTRO_VERSION="24.04"
    UBUNTU_RELEASE="24.04.5"; DISTRO_ARCH="$UBUNTU_ARCH"
    ROOTFS_DIR="$REPO_DIR/ubuntu-$DISTRO_VERSION"; EXPECTED_MARKER="$DISTRO_VERSION $DISTRO_ARCH"
    ARCHIVE_NAME="ubuntu-base-${UBUNTU_RELEASE}-base-${DISTRO_ARCH}.tar.gz"
    BASE_URL="https://cdimage.ubuntu.com/ubuntu-base/releases/$DISTRO_VERSION/release/$ARCHIVE_NAME"
    ARCHIVE_FORMAT="gz"
    case "$UBUNTU_RELEASE:$DISTRO_ARCH" in
      24.04.5:amd64) EXPECTED_CHECKSUM="e77b6f10c2590cef872b33ee9f635a0e3fd1f57fb074c0e52b5c7f56147a0c86" ;;
      24.04.5:arm64) EXPECTED_CHECKSUM="a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2" ;;
      24.04.5:armhf) EXPECTED_CHECKSUM="4fcee4d278f1c5232e085a021a85e4c6cef3853557a88d98ff380b5e5d5841bb" ;;
      *) say_error "No pinned Ubuntu Base checksum is available for $UBUNTU_RELEASE/$DISTRO_ARCH."; exit 1 ;;
    esac
    ;;
  3|4)
    DISTRO_ID="debian"; DISTRO_NAME="Debian"; DISTRO_ARCH="$DEBIAN_ARCH"
    if [[ "$choice" == 3 ]]; then DISTRO_VERSION="12"; DEBIAN_SUITE="bookworm"; else DISTRO_VERSION="13"; DEBIAN_SUITE="trixie"; fi
    ROOTFS_DIR="$REPO_DIR/debian-$DISTRO_VERSION"; EXPECTED_MARKER="Debian $DISTRO_VERSION $DISTRO_ARCH"
    ARCHIVE_NAME="debian-${DISTRO_VERSION}-${DISTRO_ARCH}.tar.xz"; ARCHIVE_FORMAT="xz"
    BASE_URL="https://doi-janky.infosiftr.net/job/tianon/job/debuerreotype/job/$DEBIAN_ARTIFACT_ARCH/lastSuccessfulBuild/artifact/$DEBIAN_SUITE/rootfs.tar.xz"
    CHECKSUM_URL="https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/dist-$DEBIAN_ARTIFACT_ARCH/$DEBIAN_SUITE/rootfs.tar.xz.sha256"
    EXPECTED_CHECKSUM=""
    ;;
  *) say_error 'Invalid choice. Run the script again and select 1, 2, 3, or 4.'; exit 2 ;;
esac

MARKER="$ROOTFS_DIR/.freeroot-version"
if [[ -f "$MARKER" ]]; then
  stored_marker="$(<"$MARKER")"
  if [[ "$DISTRO_ID" == ubuntu && "$stored_marker" == "$DISTRO_VERSION" ]]; then
    # Migrate root filesystems created by older Freeroot versions, but only
    # when their bundled Proot can run on this host architecture.
    old_proot="$ROOTFS_DIR/usr/local/bin/proot"
    if [[ -x "$old_proot" ]] && "$old_proot" --help >/dev/null 2>&1; then
      printf '%s\n' "$EXPECTED_MARKER" > "$MARKER"
    else
      say_error "The existing Ubuntu $DISTRO_VERSION rootfs has no verifiable architecture. Back it up and reinstall it for $DISTRO_ARCH, or restore it on its original architecture. No files were deleted."
      exit 1
    fi
  elif [[ "$stored_marker" != "$EXPECTED_MARKER" ]]; then
    say_error "The existing rootfs is for '$stored_marker', but this device needs '$EXPECTED_MARKER'. Back it up before reinstalling; no files were deleted."
    exit 1
  fi
elif [[ -e "$ROOTFS_DIR" ]]; then
  if [[ ! -d "$ROOTFS_DIR" || -L "$ROOTFS_DIR" ]]; then
    say_error "The destination exists but is not a regular directory: $ROOTFS_DIR"
    exit 1
  fi
  if [[ -n "$(find "$ROOTFS_DIR" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null || true)" ]]; then
    say_error "The destination is not an initialized Freeroot rootfs: $ROOTFS_DIR. Back it up and move it before installing."
    exit 1
  fi
  rmdir "$ROOTFS_DIR"
fi

if [[ ! -f "$MARKER" ]]; then
  if [[ "$ARCHIVE_FORMAT" == xz ]] && ! command -v xz >/dev/null 2>&1; then
    say_error 'Install xz (XZ Utils) to unpack the Debian root filesystem.'
    exit 1
  fi
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/freeroot.XXXXXXXX")"
  STAGE_DIR="$(mktemp -d "$REPO_DIR/.freeroot-install.XXXXXXXX")"
  printf 'Downloading %s %s rootfs for %s...\n' "$DISTRO_NAME" "$DISTRO_VERSION" "$DISTRO_ARCH"
  if [[ "$DISTRO_ID" == debian ]]; then
    if ! download_file "$CHECKSUM_URL" "$WORK_DIR/$ARCHIVE_NAME.sha256"; then
      say_error "Could not download the Debian rootfs checksum: $CHECKSUM_URL"
      exit 1
    fi
    IFS= read -r EXPECTED_CHECKSUM < "$WORK_DIR/$ARCHIVE_NAME.sha256" || true
  fi
  if ! download_file "$BASE_URL" "$WORK_DIR/$ARCHIVE_NAME"; then
    say_error "Could not download the $DISTRO_NAME rootfs: $BASE_URL"
    exit 1
  fi
  if [[ ! "$EXPECTED_CHECKSUM" =~ ^[[:xdigit:]]{64}$ ]]; then
    say_error "The expected SHA256 checksum is missing or malformed for $ARCHIVE_NAME."
    exit 1
  fi
  if [[ "$HASH_TOOL" == sha256sum ]]; then
    actual_checksum="$(sha256sum "$WORK_DIR/$ARCHIVE_NAME")"
  else
    actual_checksum="$(shasum -a 256 "$WORK_DIR/$ARCHIVE_NAME")"
  fi
  actual_checksum="${actual_checksum%% *}"
  if [[ "$actual_checksum" != "$EXPECTED_CHECKSUM" ]]; then
    say_error "$DISTRO_NAME rootfs checksum verification failed; the archive was not extracted."
    exit 1
  fi

  printf 'Extracting %s rootfs...\n' "$DISTRO_NAME"
  if [[ "$ARCHIVE_FORMAT" == xz ]]; then
    xz -dc "$WORK_DIR/$ARCHIVE_NAME" | tar -xf - -C "$STAGE_DIR"
  else
    tar -xzf "$WORK_DIR/$ARCHIVE_NAME" -C "$STAGE_DIR"
  fi
  mkdir -p "$STAGE_DIR/root" "$STAGE_DIR/usr/local/bin" "$STAGE_DIR/etc"
  rm -f "$STAGE_DIR/etc/resolv.conf"
  printf 'nameserver 1.1.1.1\nnameserver 1.0.0.1\n' > "$STAGE_DIR/etc/resolv.conf"
  printf '%s\n' "$EXPECTED_MARKER" > "$STAGE_DIR/.freeroot-version"

  if [[ -e "$ROOTFS_DIR" ]]; then
    say_error "The destination appeared during installation: $ROOTFS_DIR. Another installer may be running."
    exit 1
  fi
  mv -- "$STAGE_DIR" "$ROOTFS_DIR"
  STAGE_DIR=""
  printf '%s %s is installed.\n' "$DISTRO_NAME" "$DISTRO_VERSION"
fi

if [[ ! -x "$ROOTFS_DIR/bin/bash" ]]; then
  say_error "The $DISTRO_NAME rootfs is missing /bin/bash and cannot be started: $ROOTFS_DIR. Back it up before reinstalling."
  exit 1
fi
if [[ ! -s "$ROOTFS_DIR/etc/resolv.conf" ]]; then
  mkdir -p "$ROOTFS_DIR/etc"
  rm -f "$ROOTFS_DIR/etc/resolv.conf"
  printf 'nameserver 1.1.1.1\nnameserver 1.0.0.1\n' > "$ROOTFS_DIR/etc/resolv.conf"
fi

mkdir -p "$ROOTFS_DIR/root"
printf '\nStarting %s %s with Proot (%s)...\n' "$DISTRO_NAME" "$DISTRO_VERSION" "$PROOT_ARCH"
PROOT_ARGS=("--rootfs=$ROOTFS_DIR" -0 -w /root)
for host_mount in /dev /proc /sys; do
  if [[ -d "$host_mount" ]]; then PROOT_ARGS+=(-b "$host_mount"); fi
done
PROOT_ARGS+=(--kill-on-exit)
if [[ ! -x "$ROOTFS_DIR/usr/bin/true" ]]; then
  say_error "The $DISTRO_NAME rootfs is missing /usr/bin/true and cannot be preflighted: $ROOTFS_DIR"
  exit 1
fi
if ! preflight_output="$("$PROOT_BIN" "${PROOT_ARGS[@]}" /usr/bin/true 2>&1)"; then
  printf '%s\n' "$preflight_output" >&2
  say_error 'Proot could not start a guest process. Check that the Linux kernel permits ptrace and that this environment does not restrict Proot.'
  exit 1
fi
cleanup
WORK_DIR=""
trap - EXIT INT TERM
exec "$PROOT_BIN" "${PROOT_ARGS[@]}" /bin/bash --login
