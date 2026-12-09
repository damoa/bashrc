#!/usr/bin/env bash
set -euo pipefail

has_apt_candidate() {
  local pkg="$1"
  # Locale-independent: apt-cache show exits non-zero when package is unavailable.
  apt-cache show "$pkg" >/dev/null 2>&1
}

echo "Refreshing apt package index..."
sudo apt-get update

ARCH="$(uname -m)"
QEMU_PACKAGE=""

case "$ARCH" in
  x86_64|amd64)
    for candidate in qemu-system-x86 qemu-system-x86-hwe qemu-system qemu-system-hwe; do
      if has_apt_candidate "$candidate"; then
        QEMU_PACKAGE="$candidate"
        break
      fi
    done
    ;;
  aarch64|arm64)
    for candidate in qemu-system-arm qemu-system-arm-hwe qemu-system qemu-system-hwe; do
      if has_apt_candidate "$candidate"; then
        QEMU_PACKAGE="$candidate"
        break
      fi
    done
    ;;
  *)
    for candidate in qemu-system qemu-system-hwe; do
      if has_apt_candidate "$candidate"; then
        QEMU_PACKAGE="$candidate"
        break
      fi
    done
    ;;
esac

if [ -z "$QEMU_PACKAGE" ]; then
  echo "No compatible qemu-system package found for architecture: $ARCH"
  echo "Tried: qemu-system-x86, qemu-system-x86-hwe, qemu-system-arm, qemu-system-arm-hwe, qemu-system, qemu-system-hwe"
  exit 1
fi

echo "Using QEMU package: $QEMU_PACKAGE"
echo "Installing virt-manager and required GI/Python build dependencies..."
sudo apt-get install -y --no-install-recommends \
  virt-manager \
  libvirt-daemon-system \
  "$QEMU_PACKAGE" \
  qemu-system-modules-spice \
  qemu-utils \
  gir1.2-spiceclientgtk-3.0 \
  spice-vdagent \
  pkg-config \
  build-essential \
  gobject-introspection \
  libgirepository-2.0-dev \
  libcairo2-dev \
  python3-dev

echo "Enabling libvirt service..."
sudo systemctl enable --now libvirtd

echo "Adding current user to virtualization groups (if present)..."
if getent group kvm >/dev/null; then
  sudo usermod -aG kvm "$USER"
fi
if getent group libvirt >/dev/null; then
  sudo usermod -aG libvirt "$USER"
fi

echo

echo "Done."
echo "Run this to start virt-manager:"
echo "  virt-manager"
echo

echo "If group membership was updated, log out/in once before using KVM acceleration."
