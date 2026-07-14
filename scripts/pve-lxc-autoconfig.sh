#!/bin/bash
# =============================================================
# pve-lxc-autoconfig.sh
# Automatically inject AppArmor profile into Ubuntu CT
# Called by systemd path unit when there are newly created CT
#
# Path  : /usr/local/bin/pve-lxc-autoconfig.sh
# =============================================================

set -uo pipefail

LXC_CONF_DIR="/etc/pve/lxc"
APPARMOR_PROFILE="lxc-ubuntu-modern"
LOGFILE="/var/log/pve-lxc-autoconfig.log"

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOGFILE"
}

# Wait for pct done writing config
sleep 2

log "=== Scan CT configs ==="

for conf in "${LXC_CONF_DIR}"/*.conf; do
  [ -f "$conf" ] || continue

  CTID=$(basename "$conf" .conf)

  # Only for ostype ubuntu
  OSTYPE=$(grep -i '^ostype:' "$conf" 2>/dev/null | awk '{print $2}' | tr -d '[:space:]')
  [ "$OSTYPE" = "ubuntu" ] || continue

  # IDEMPOTENCY: check whether profile is exists.
  # we don't need to write comment line
  if grep -q "^lxc.apparmor.profile:" "$conf" 2>/dev/null; then
    continue
  fi

  # Inject profile
  echo "lxc.apparmor.profile: ${APPARMOR_PROFILE}" >> "$conf"
  log "CT ${CTID}: lxc.apparmor.profile=${APPARMOR_PROFILE} has been added"

done

log "=== Scan done ==="
