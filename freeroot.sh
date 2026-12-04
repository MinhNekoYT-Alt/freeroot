#!/usr/bin/env bash
set -Eeuo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RETRY_COUNT=3

say_error() { printf 'Lỗi: %s\n' "$*" >&2; }

case "$(uname -m)" in
  x86_64|amd64) PROOT_ARCH="amd64"; UBUNTU_ARCH="amd64" ;;
  aarch64|arm64) PROOT_ARCH="aarch64"; UBUNTU_ARCH="arm64" ;;
  armv7l|armv8l) PROOT_ARCH="armv7"; UBUNTU_ARCH="armhf" ;;
  *) say_error "Kiến trúc CPU không được hỗ trợ: $(uname -m) (hỗ trợ x86_64, aarch64 và ARM 32-bit ARMv7)."; exit 1 ;;
esac

PROOT_BIN="$REPO_DIR/proot-$PROOT_ARCH"
if [[ ! -x "$PROOT_BIN" ]]; then
  say_error "Không tìm thấy file Proot có thể chạy: $PROOT_BIN"
  exit 1
fi

printf '\nFreeroot — chọn Ubuntu để khởi chạy\n'
printf '  1) Ubuntu 22.04 LTS\n'
printf '  2) Ubuntu 24.04 LTS\n'
read -r -p 'Lựa chọn [1-2]: ' choice

case "$choice" in
  1) UBUNTU_VERSION="22.04"; UBUNTU_RELEASE="22.04.5" ;;
  2) UBUNTU_VERSION="24.04"; UBUNTU_RELEASE="24.04.3" ;;
  *) say_error 'Lựa chọn không hợp lệ. Hãy chạy lại và chọn 1 hoặc 2.'; exit 2 ;;
esac

ROOTFS_DIR="$REPO_DIR/ubuntu-$UBUNTU_VERSION"
MARKER="$ROOTFS_DIR/.freeroot-version"
ARCHIVE="/tmp/freeroot-ubuntu-base-${UBUNTU_RELEASE}-${UBUNTU_ARCH}.tar.gz"
BASE_URL="https://cdimage.ubuntu.com/ubuntu-base/releases/$UBUNTU_VERSION/release/ubuntu-base-${UBUNTU_RELEASE}-base-${UBUNTU_ARCH}.tar.gz"

if [[ -f "$MARKER" ]] && [[ "$(<"$MARKER")" != "$UBUNTU_VERSION" ]]; then
  say_error "Root filesystem trong $ROOTFS_DIR không khớp Ubuntu $UBUNTU_VERSION. Xóa thư mục này rồi chạy lại để cài mới."
  exit 1
fi

if [[ ! -f "$MARKER" ]]; then
  if [[ -n "$(find "$ROOTFS_DIR" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null || true)" ]]; then
    say_error "Thư mục đích không rỗng nhưng chưa được Freeroot khởi tạo: $ROOTFS_DIR"
    say_error 'Hãy sao lưu rồi đổi tên hoặc xóa thư mục đó trước khi cài.'
    exit 1
  fi
  mkdir -p "$ROOTFS_DIR"
  printf 'Đang tải Ubuntu Base %s cho %s...\n' "$UBUNTU_VERSION" "$UBUNTU_ARCH"
  if ! curl --fail --location --retry "$RETRY_COUNT" --connect-timeout 20 "$BASE_URL" --output "$ARCHIVE"; then
    rm -f "$ARCHIVE"
    say_error "Không tải được Ubuntu Base: $BASE_URL"
    rmdir "$ROOTFS_DIR" 2>/dev/null || true
    exit 1
  fi
  if ! tar -xzf "$ARCHIVE" -C "$ROOTFS_DIR"; then
    rm -f "$ARCHIVE"
    say_error 'Giải nén Ubuntu Base thất bại.'
    exit 1
  fi
  rm -f "$ARCHIVE"
  mkdir -p "$ROOTFS_DIR/usr/local/bin" "$ROOTFS_DIR/root"
  install -m 0755 "$PROOT_BIN" "$ROOTFS_DIR/usr/local/bin/proot"
  printf 'nameserver 1.1.1.1\nnameserver 1.0.0.1\n' > "$ROOTFS_DIR/etc/resolv.conf"
  printf '%s\n' "$UBUNTU_VERSION" > "$MARKER"
fi

mkdir -p "$ROOTFS_DIR/root"
printf '\nĐang khởi chạy Ubuntu %s bằng Proot (%s)...\n' "$UBUNTU_VERSION" "$PROOT_ARCH"
cd "$ROOTFS_DIR"
exec "$ROOTFS_DIR/usr/local/bin/proot" \
  --rootfs="$ROOTFS_DIR" \
  -0 -w /root \
  -b /dev -b /proc -b /sys -b /etc/resolv.conf \
  --kill-on-exit
