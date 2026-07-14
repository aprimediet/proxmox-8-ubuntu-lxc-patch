#!/bin/bash
# =============================================================
# setup.sh
# Install all one run time in proxmox host
# Usage: bash setup.sh
# =============================================================

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scripts"

echo "============================================"
echo " Proxmox Ubuntu LXC Auto-Config Installer"
echo "============================================"
echo ""

# --- 1. AppArmor profile ---
echo "[1/5] Install AppArmor profile lxc-ubuntu-modern..."
mkdir -p /etc/apparmor.d/lxc
cp "${SCRIPT_DIR}/lxc-ubuntu-modern" /etc/apparmor.d/lxc/lxc-ubuntu-modern
apparmor_parser -r -T -W /etc/apparmor.d/lxc-containers
echo "      OK — profile dimuat"

# --- 2. Main script ---
echo "[2/5] Install script pve-lxc-autoconfig.sh..."
cp "${SCRIPT_DIR}/pve-lxc-autoconfig.sh" /usr/local/bin/pve-lxc-autoconfig.sh
chmod +x /usr/local/bin/pve-lxc-autoconfig.sh
echo "      OK"

# --- 3. Systemd units ---
echo "[3/5] Install systemd units..."
cp "${SCRIPT_DIR}/pve-lxc-autoconfig.path"    /etc/systemd/system/
cp "${SCRIPT_DIR}/pve-lxc-autoconfig.service" /etc/systemd/system/

systemctl daemon-reload
systemctl enable --now pve-lxc-autoconfig.path
echo "      OK — path watcher active"

# --- 4. (Optional) ubuntu.common.conf patch ---
echo "[4/5] Patch /usr/share/lxc/config/ubuntu.common.conf..."
UBUNTU_CONF="/usr/share/lxc/config/ubuntu.common.conf"
PATCH_MARKER="# pve-autoconfig: nesting patch"

if [ -f "$UBUNTU_CONF" ]; then
  if grep -q "$PATCH_MARKER" "$UBUNTU_CONF"; then
    echo "      Patched already, skipping..."
  else
    # Backup dulu
    cp "$UBUNTU_CONF" "${UBUNTU_CONF}.bak"
    cat >> "$UBUNTU_CONF" << 'PATCH'

# pve-autoconfig: nesting patch
# Allows ubuntu 24+ systemd mount cgroup2 and security fs
lxc.mount.auto = cgroup:mixed
PATCH
    echo "      OK — ubuntu.common.conf patched"
  fi
else
  echo "      WARN: ${UBUNTU_CONF} not found, skipping..."
fi

# --- 5. Run for already existed CT ---
echo "[5/5] Scan already existed CT..."
bash /usr/local/bin/pve-lxc-autoconfig.sh
echo "      OK"

echo ""
echo "============================================"
echo " Setup done!"
echo ""
echo " How it works:"
echo "   - Every newly created CT with ostype=ubuntu"
echo "     will automatically get:"
echo "     * lxc.apparmor.profile: lxc-ubuntu-modern"
echo ""
echo " Log: /var/log/pve-lxc-autoconfig.log"
echo ""
echo " How to verify:"
echo "   systemctl status pve-lxc-autoconfig.path"
echo "   aa-status | grep lxc-ubuntu-modern"
echo "============================================"
