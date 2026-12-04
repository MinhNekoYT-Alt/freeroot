#!/usr/bin/env bash
set -Eeuo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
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

for required_command in curl tar sha256sum grep mktemp find; do
  if ! command -v "$required_command" >/dev/null 2>&1; then
    say_error "Required command not found: $required_command"
    exit 1
  fi
done

case "$(uname -m)" in
  x86_64|amd64) PROOT_ARCH="amd64"; UBUNTU_ARCH="amd64" ;;
  aarch64|arm64) PROOT_ARCH="aarch64"; UBUNTU_ARCH="arm64" ;;
  armv7l|armv8l) PROOT_ARCH="armv7"; UBUNTU_ARCH="armhf" ;;
  *) say_error "Unsupported CPU architecture: $(uname -m). Supported: x86_64, aarch64, and 32-bit ARMv7."; exit 1 ;;
esac

PROOT_BIN="$REPO_DIR/proot-$PROOT_ARCH"
if [[ ! -f "$PROOT_BIN" || ! -x "$PROOT_BIN" ]]; then
  say_error "Missing executable Proot binary: $PROOT_BIN"
  exit 1
fi

printf '\nFreeroot - choose an Ubuntu release\n'
printf '  1) Ubuntu 22.04 LTS\n'
printf '  2) Ubuntu 24.04 LTS\n'
if ! read -r -p 'Choice [1-2]: ' choice; then
  say_error 'No choice was entered.'
  exit 2
fi

case "$choice" in
  1) UBUNTU_VERSION="22.04"; UBUNTU_RELEASE="22.04.5" ;;
  2) UBUNTU_VERSION="24.04"; UBUNTU_RELEASE="24.04.5" ;;
  *) say_error 'Invalid choice. Run the script again and select 1 or 2.'; exit 2 ;;
esac

ROOTFS_DIR="$REPO_DIR/ubuntu-$UBUNTU_VERSION"
MARKER="$ROOTFS_DIR/.freeroot-version"
EXPECTED_MARKER="$UBUNTU_VERSION $UBUNTU_ARCH"
ARCHIVE_NAME="ubuntu-base-${UBUNTU_RELEASE}-base-${UBUNTU_ARCH}.tar.gz"
BASE_URL="https://cdimage.ubuntu.com/ubuntu-base/releases/$UBUNTU_VERSION/release/$ARCHIVE_NAME"
CHECKSUMS_URL="https://cdimage.ubuntu.com/ubuntu-base/releases/$UBUNTU_VERSION/release/SHA256SUMS"

if [[ -f "$MARKER" ]]; then
  stored_marker="$(<"$MARKER")"
  if [[ "$stored_marker" == "$UBUNTU_VERSION" ]]; then
    # Migrate root filesystems created by older Freeroot versions, but only
    # when their bundled Proot can run on this host architecture.
    old_proot="$ROOTFS_DIR/usr/local/bin/proot"
    if [[ -x "$old_proot" ]] && "$old_proot" --help >/dev/null 2>&1; then
      printf '%s\n' "$EXPECTED_MARKER" > "$MARKER"
    else
      say_error "The existing Ubuntu $UBUNTU_VERSION rootfs has no verifiable architecture. Back it up and reinstall it for $UBUNTU_ARCH, or restore it on its original architecture. No files were deleted."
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
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/freeroot.XXXXXXXX")"
  STAGE_DIR="$(mktemp -d "$REPO_DIR/.freeroot-install.XXXXXXXX")"
  printf 'Downloading Ubuntu Base %s for %s...\n' "$UBUNTU_VERSION" "$UBUNTU_ARCH"
  curl --fail --location --retry "$RETRY_COUNT" --connect-timeout 20 "$BASE_URL" --output "$WORK_DIR/$ARCHIVE_NAME"
  curl --fail --location --retry "$RETRY_COUNT" --connect-timeout 20 "$CHECKSUMS_URL" --output "$WORK_DIR/SHA256SUMS"

  checksum_line="$(grep -F " *$ARCHIVE_NAME" "$WORK_DIR/SHA256SUMS" || true)"
  checksum_count="$(grep -F -c " *$ARCHIVE_NAME" "$WORK_DIR/SHA256SUMS" || true)"
  if [[ "$checksum_count" != 1 || -z "$checksum_line" ]]; then
    say_error "No unique official checksum was found for $ARCHIVE_NAME."
    exit 1
  fi
  printf '%s\n' "$checksum_line" > "$WORK_DIR/archive.sha256"
  if ! (cd "$WORK_DIR" && sha256sum --check --status archive.sha256); then
    say_error 'Ubuntu Base checksum verification failed; the archive was not extracted.'
    exit 1
  fi

  printf 'Extracting Ubuntu Base...\n'
  tar -xzf "$WORK_DIR/$ARCHIVE_NAME" -C "$STAGE_DIR"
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
  printf 'Ubuntu %s is installed.\n' "$UBUNTU_VERSION"
fi

if [[ ! -x "$ROOTFS_DIR/bin/bash" ]]; then
  say_error "The Ubuntu rootfs is missing /bin/bash and cannot be started: $ROOTFS_DIR. Back it up before reinstalling."
  exit 1
fi
if [[ ! -s "$ROOTFS_DIR/etc/resolv.conf" ]]; then
  mkdir -p "$ROOTFS_DIR/etc"
  rm -f "$ROOTFS_DIR/etc/resolv.conf"
  printf 'nameserver 1.1.1.1\nnameserver 1.0.0.1\n' > "$ROOTFS_DIR/etc/resolv.conf"
fi

mkdir -p "$ROOTFS_DIR/root"
printf '\nStarting Ubuntu %s with Proot (%s)...\n' "$UBUNTU_VERSION" "$PROOT_ARCH"
cleanup
WORK_DIR=""
trap - EXIT INT TERM
exec "$PROOT_BIN" \
  --rootfs="$ROOTFS_DIR" \
  -0 -w /root \
  -b /dev -b /sys -b /proc \
  --kill-on-exit \
  /bin/bash --login
