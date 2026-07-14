# proxmox-8-ubuntu-lxc-patch

Automatically apply a modern AppArmor profile to Ubuntu LXC containers on Proxmox VE 8, so that Ubuntu 24.04+ (and newer) guests boot cleanly under systemd.

## The problem

Ubuntu 24.04+ ships a newer systemd that mounts `cgroup2`, sandboxes its own units (`systemd-resolved`, `systemd-logind`, `systemd-networkd`), and — on Ubuntu 26 — uses systemd credentials (`LoadCredential`/`ImportCredential`). Proxmox 8's stock `lxc-default-cgns` AppArmor profile denies several of the mount operations these features rely on, which leads to failed services, noisy AppArmor `DENIED` logs, and containers that don't come up cleanly.

This project ships a permissive-but-scoped AppArmor profile (`lxc-ubuntu-modern`) and wires up a systemd path watcher that injects it into **every** Ubuntu container automatically — both existing ones and any created later — without you having to edit each container's config by hand.

## What it installs

| Component | Destination | Purpose |
|-----------|-------------|---------|
| `lxc-ubuntu-modern` | `/etc/apparmor.d/lxc/lxc-ubuntu-modern` | AppArmor profile allowing the mounts modern systemd needs |
| `pve-lxc-autoconfig.sh` | `/usr/local/bin/pve-lxc-autoconfig.sh` | Scans `/etc/pve/lxc/*.conf` and injects `lxc.apparmor.profile` into Ubuntu CTs |
| `pve-lxc-autoconfig.path` | `/etc/systemd/system/` | Watches `/etc/pve/lxc` and triggers the script on change |
| `pve-lxc-autoconfig.service` | `/etc/systemd/system/` | Oneshot unit that runs the script |
| `ubuntu.common.conf` patch | `/usr/share/lxc/config/ubuntu.common.conf` | Adds `lxc.mount.auto = cgroup:mixed` (backup saved as `.bak`) |

## Installation

Run on the **Proxmox host** as root:

```bash
git clone <this-repo> proxmox-8-ubuntu-lxc-patch
cd proxmox-8-ubuntu-lxc-patch
bash setup.sh
```

The installer:

1. Installs the AppArmor profile and reloads the LXC container profiles.
2. Installs the auto-config script to `/usr/local/bin`.
3. Installs and enables the systemd `.path` watcher.
4. Patches `ubuntu.common.conf` (idempotent — it uses a marker and backs up the original).
5. Runs one pass immediately so existing Ubuntu containers are configured.

## How it works

Whenever a `.conf` file under `/etc/pve/lxc` changes, `pve-lxc-autoconfig.path` fires the oneshot service, which runs `pve-lxc-autoconfig.sh`. The script:

- Waits briefly for `pct` to finish writing the config.
- Iterates over every container config.
- Skips any container whose `ostype` is not `ubuntu`.
- Skips containers that already have a `lxc.apparmor.profile:` line (idempotent).
- Appends `lxc.apparmor.profile: lxc-ubuntu-modern` to matching containers.

The result: create an Ubuntu container in the Proxmox UI or with `pct create`, and the profile is attached for you.

> **Note:** the profile ships with the `complain` flag, so it logs rather than blocks. Once you've confirmed your containers behave, you can switch it to enforce mode by removing `complain` from the profile header and reloading AppArmor.

## Verifying

```bash
# path watcher is active
systemctl status pve-lxc-autoconfig.path

# profile is loaded
aa-status | grep lxc-ubuntu-modern

# what the auto-config did
cat /var/log/pve-lxc-autoconfig.log
```

## Uninstalling

```bash
systemctl disable --now pve-lxc-autoconfig.path
rm /etc/systemd/system/pve-lxc-autoconfig.{path,service}
rm /usr/local/bin/pve-lxc-autoconfig.sh
rm /etc/apparmor.d/lxc/lxc-ubuntu-modern
systemctl daemon-reload
apparmor_parser -r -T -W /etc/apparmor.d/lxc-containers

# restore the original ubuntu.common.conf if you patched it
mv /usr/share/lxc/config/ubuntu.common.conf.bak /usr/share/lxc/config/ubuntu.common.conf
```

The `lxc.apparmor.profile:` lines added to individual container configs are left in place — remove them by hand if you want containers to fall back to the Proxmox default.

## Requirements

- Proxmox VE 8.x
- Containers with `ostype: ubuntu` (targets Ubuntu 24.04+; also covers Ubuntu 26 systemd credentials)
- Root access on the Proxmox host

## Security note

`lxc-ubuntu-modern` is more permissive than the Proxmox default — it allows the additional mount operations modern systemd needs inside the container. This is appropriate for **trusted** Ubuntu workloads. Do not apply it to untrusted or hostile tenants without reviewing the granted mount permissions against your threat model.
