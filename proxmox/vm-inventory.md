# VM inventory

## Proxmox host (laptop) — inventory 2026-12-05

| Item | Value |
|---|---|
| Hostname | `pve.home.arpa` |
| Proxmox | VE 9.3.1, kernel 7.0.14-31-pve, EFI + Secure Boot |
| CPU / RAM | i7-10750H 6c/12t, 15 GiB usable, 8 GiB swap (on HDD) |
| NICs | `nic0` Ethernet (in `vmbr0`), `wlo1` Wi-Fi (down, unused) |
| Network (before chunk 01B) | `vmbr0` static `192.168.0.231/24`, gw `192.168.0.1` |
| Disk `sda` | 931.5 GB **HDD** — Proxmox: EFI, LVM `pve` (swap 8G, root 96G, thin pool `data` 793.8G) |
| Disk `nvme0n1` | 476.9 GB **NVMe SSD** — not used by Proxmox; partition layout looks like a Windows install (EFI, MSR, main, recovery). **Do not touch** (ADR-0007). |
| Storage | `local` (dir, 96G root), `local-lvm` (lvmthin, 794G, empty) |

Leftover in `/etc/network/interfaces`: `iface nic1 inet manual`, but no `nic1` exists. Removed in chunk 01B.

### Host listeners (before hardening)

| Port | Bound to | Process | Needed? |
|---|---|---|---|
| TCP 22 | all | sshd | yes — admin only: firewall allows `tailscale0` only (since chunk 13; `home-mgmt` = break-glass) |
| TCP 8006 | all | pveproxy (web UI) | yes — admin only: `tailscale0` only (since chunk 13) |
| TCP 3128 | all | spiceproxy | no (SPICE unused) — blocked by firewall |
| TCP/UDP 111 | all | rpcbind | no (NFS unused) — disabled in chunk 01B |
| TCP 85 | 127.0.0.1 | pvedaemon | local only |
| TCP 25 | 127.0.0.1 | postfix | local only |
| UDP 323 | 127.0.0.1 | chronyd | local only |

### Host after chunk 01B (2026-12-05, after reboot)

| Item | Value |
|---|---|
| `vmbr0` | DHCP, router gave `192.168.0.231/24` (lease in `/var/lib/dhcp/dhclient.vmbr0.leases`) |
| `vmbr1` | `10.27.0.1/24`, no ports |
| `tailscale0` | `<ts-pve>`, node `pve`, `tag:pve` |
| `/etc/hosts` | `10.27.0.1 pve.home.arpa pve` |
| IP forwarding | on (`/etc/sysctl.d/99-homelab-forward.conf`) |
| Firewall | `table inet homelab`, `nftables.service` enabled, boots in `away` |

| Port | Bound to | Process | Reachable from |
|---|---|---|---|
| TCP 22 | all | sshd | `tailscale0` always; `vmbr0` only in `home` |
| TCP 8006 | all | pveproxy | `tailscale0` always; `vmbr0` only in `home` |
| TCP 3128 | all | spiceproxy | nowhere (firewall drop) |
| UDP 41641 | all | tailscaled | anywhere (direct Tailscale connections) |
| UDP 68 | all | dhclient | `vmbr0` (DHCP) |
| TCP 25, 85 / UDP 323 | localhost | postfix, pvedaemon, chronyd | local only |
| TCP high ports | Tailscale IP only | tailscaled (internal) | tailnet |
| TCP/UDP 111 | — | rpcbind **disabled** | — |

## VMs

| VM | VMID | OS | vCPU | RAM | Disk | NIC | IP | Tailscale name | Created |
|---|---|---|---:|---:|---:|---|---|---|---|
| `debian13-tpl` (template) | 9000 | Debian 13 genericcloud | 1 | 1 GB | 3 GB | VirtIO, `vmbr1` | per clone | — | 2026-12-05 |
| `auth01` | 120 | Debian 13 | 2 | 1.5 GB | 10 GB | VirtIO, `vmbr1` | `10.27.0.20` | — (no Tailscale yet; SSH via `pve` jump) | 2026-12-06 |
| `edge01` | 121 | Debian 13 | 1 | 1.5 GB | 10 GB | VirtIO, `vmbr1` | `10.27.0.21` | `edge01` <ts-edge01> | 2026-12-05 |
| `media01` | 122 | Debian 13 | 2 | 4.5 GB (5.5 until chunk 14) | 28 GB | VirtIO, `vmbr1` | `10.27.0.22` | `media01` <ts-media01> | 2026-12-05 |
| `game01` | 123 | Debian 13 | 2 | 3.5 GB | 12 GB | VirtIO, `vmbr1` | `10.27.0.23` | `game01` <ts-game01> | 2026-12-05 |

Common settings: `cpu host`, balloon off, VirtIO SCSI single, `iothread=1`, `discard=on`, serial
console, QEMU agent flag on, `onboot=1` with start order edge01 → media01 → game01. Cloud-init:
user `labadmin` (sudo), admin SSH key only, gateway `10.27.0.1`, DNS `9.9.9.9 1.1.1.1`,
search domain `home.arpa`, package upgrade on first boot.

Image: `debian-13-genericcloud-amd64.qcow2` from `cloud.debian.org/images/cloud/trixie/latest`,
SHA512 verified against `SHA512SUMS` on 2026-12-05. Kernel at first boot: `6.12.118+deb13-cloud-amd64`.

Snapshots: at most one temporary snapshot per VM; delete after the test.

## VM listener inventory

Run `sudo ss -tulpn` before and after each install chunk; paste trimmed output here.

### All three VMs — before (chunk 02, identical)

| Port | Bound to | Process | Action |
|---|---|---|---|
| TCP 22 | all | sshd | keep (admin only, chunk 03 firewall) |
| TCP/UDP 53 | 127.0.0.53 / 127.0.0.54 | systemd-resolved | local stub only, fine |
| TCP/UDP 5355 | all | systemd-resolved (LLMNR) | **disable in chunk 03** |

### All three VMs — after chunk 03 (identical)

| Port | Bound to | Process | Reachable from |
|---|---|---|---|
| TCP 22 | all | sshd | `10.27.0.1` (jump host) and `tailscale0` only; `sshadmins` group only |
| TCP/UDP 53 | 127.0.0.53 / 127.0.0.54 | systemd-resolved stub | local only |

Installed: Docker 29.10.1, Compose v5.8.1, qemu-guest-agent, unattended-upgrades, nftables.
nftables tables after reboot: `inet vmfw` (ours) + `ip/ip6 nat` and `ip/ip6 filter` (Docker).

### edge01
- After chunk 05: + UDP/TCP 53 on `10.27.0.21` and `<ts-edge01>` (CoreDNS, container
  `edge01-dns-1`, host networking); allowed by `services.d/10-dns.nft`. All VMs: resolved sends
  `~home.arpa` to `10.27.0.21`.
- After chunk 08: + TCP `*:80` (Traefik, host networking; `20-web.nft`), `127.0.0.1:8082` (ping, local only).

### media01
- Data disk (2026-12-06): `scsi1` 300 GB thin, `backup=0`, ext4 label `media` → `/srv/media`
  (`nofail`), folders `library/{movies,shows}`, `downloads`, `uploads`, `root:media` 2775.
- After chunk 08: + TCP `10.27.0.22:8080` (docker-proxy → join page, UID 25080); `backend_guard`
  forward chain lets only `10.27.0.21` reach published container ports.
- After chunk 09: + `10.27.0.22:8096` (docker-proxy → Jellyfin, UID 25096:2000).
- After chunk 10: + `10.27.0.22:9000` (docker-proxy → Authentik server, UID 25900); worker (UID 25900) and PostgreSQL (UID 70) publish nothing. Networks `apps`, `authentik`, `authentik-db` (internal). Data in `/var/lib/homelab/authentik/data` (25900, 0700) and volume `ak-db`.
- After chunk 11: no new published port. + `ak-ldap` (Authentik LDAP outpost, UID 25902) listening on 3389 only inside the internal Docker network `ldap`, shared with Jellyfin. Jellyfin LDAP plugin config in volume `jf-config` (`plugins/configurations/LDAP-Auth.xml`, 0600).
- After chunk 12: + `10.27.0.22:8081` (docker-proxy → admin app, nginx UID 25081, network `apps`). Forward auth runs in the embedded outpost of `authentik-server` (port 9000, no new port).
- After chunk 13: `services.d/30-backend-guard.nft` also rejects (TCP reset) `edge01` → 8080/8081/8096/9000 when the container is down (INC-01).

### game01
- After chunk 06: + TCP `*:25565` (java in container `game01-minecraft-1`, host networking, UID
  25565); allowed by `services.d/20-minecraft.nft`. No 25575 (RCON off), no query port.
- After chunk 12: + `10.27.0.23:8080` (docker-proxy → world map, nginx UID 25082, read-only, 64 MiB, serves `/var/lib/homelab/world-map`). uNmINeD binary in `/var/lib/homelab/unmined` (not running). New `services.d/30-backend-guard.nft` (same as media01): only `10.27.0.21` reaches published container ports.
- After chunk 13: same fail-fast reject for 8080 (INC-01).
