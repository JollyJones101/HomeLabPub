# HomeLab — personal enterprise-style lab

A small, segmented self-hosted environment for **friends, family and guests**, built on the
structure of the school assignment
[ch11-enterprise-integratieopdracht-student.md](ch11-enterprise-integratieopdracht-student.md)
("PixelPeak Studios"). The core of the assignment is kept; the audience changes from a company to
a household. All differences are recorded in
[ADR-0001](docs/architecture/decisions/ADR-0001-personal-adaptation.md).

> Network reachability ≠ authentication ≠ authorisation ≠ application access.
> Being on the tailnet does not get you into everything; being able to log in does not get you
> every service.

## Contents

1. [What it offers](#what-it-offers)
2. [How it fits together](#how-it-fits-together)
3. [Hosts](#hosts)
4. [What is reachable from where](#what-is-reachable-from-where)
5. [Accounts and groups](#accounts-and-groups)
6. [Software](#software)
7. [Status](#status)
8. [Documentation map](#documentation-map)
9. [Repository layout](#repository-layout)
10. [Rules for this repo](#rules-for-this-repo)

## What it offers

| Service | Who | Path | Address |
|---|---|---|---|
| Jellyfin (media) | family (`hl-media`) | home/Tailscale: Traefik → Jellyfin → LDAP against Authentik on `auth01`. Internet (browser only): `vps01` → Authentik login first, then Jellyfin's own login | `jellyfin.jollyhome.party` |
| Film/series requests | family (`hl-media`) | a favourite in the JellyBridge library in Jellyfin, or Seerr (Jellyfin login; from the internet behind the same Authentik gate) → admin approves → Radarr/Sonarr → qBittorrent (through the tunnel to `vps01`) → library | `requests.jollyhome.party` |
| Minecraft Java | friends who play (`hl-players`) | LAN direct; Tailscale with a group-restricted ACL; or the public IP of `vps01`, forwarded over Tailscale to `game01` (D-10). Online-mode + whitelist decide who plays on every path | `mc.jollyhome.party` |
| Join page | anyone invited (guests) | Traefik, no login, static; links to enrolment | `join.jollyhome.party` |
| Accounts (Authentik) | everyone with an account | login, invitation-only enrolment, own password and settings; the bare domain `jollyhome.party` redirects here | `auth.jollyhome.party` |
| World map | approved map viewers (`hl-map-viewers`) | Traefik → Authentik forward auth (group) → backend on `game01`; also from the internet, same login | `map.jollyhome.party` |
| Admin page | me (`hl-admins` + TOTP) | home/Tailscale: Traefik → forward auth + admin group + TOTP | `admin.jollyhome.party` |
| Download admin UIs | me (`hl-admins` + TOTP) | home/Tailscale: Traefik → forward auth + admin group + TOTP → Radarr, Sonarr, Prowlarr, qBittorrent | `radarr` `sonarr` `prowlarr` `torrent` `.jollyhome.party` |

Torrents: legal sources only (R-26, R-37). They leave from `vps01`, never from the home IP.

## How it fits together

```text
                       Internet
           ┌──────────────┴───────────────┐
   home network / any network        vps01 (Oracle, public IP)
           │                          443  → HAProxy (SNI allow-list) ─┐
   laptop: Proxmox VE (portable)      25565 → Minecraft forward ───────┤ over Tailscale
     vmbr0 outer network               WireGuard ← qBittorrent exit    │
     vmbr1 lab 10.27.0.0/24                                            │
       ├─ auth01  .20  Authentik + LDAP outpost                        │
       ├─ edge01  .21  Traefik + CoreDNS  ◄────────────────────────────┘ (:8443 "public")
       ├─ media01 .22  Jellyfin, Seerr, *arr, qBittorrent in gluetun
       └─ game01  .23  Minecraft + world map  ◄── 25565
```

- **One way into the web apps:** Traefik on `edge01`. Backends accept connections only from
  `edge01` (nftables in `DOCKER-USER`), so nothing skips the proxy or the login.
- **Portable lab:** the VMs sit on an internal network behind the Proxmox host, so the laptop can
  move between networks without anything inside changing. Location profiles (`home` / `away`)
  decide what the host publishes on the outer network
  ([ADR-0006](docs/architecture/decisions/ADR-0006-portable-lab-network.md)).
- **Tailscale** for reach from outside: every VM is its own node with a tag, no subnet router, no
  exit node ([tailscale-policy.md](docs/access/tailscale-policy.md)).
- **Public entry through `vps01`:** TLS passes through untouched to `edge01`, so the keys never leave
  the house; only the public names get through
  ([ADR-0008](docs/architecture/decisions/ADR-0008-public-domain-and-vps-gateway.md),
  [oracle/vps01.md](oracle/vps01.md)).
- **HTTPS everywhere:** one wildcard Let's Encrypt certificate for `*.jollyhome.party` (DNS-01 at
  Cloudflare). At home and on the tailnet the names resolve to internal addresses (split DNS).

More: [architecture overview](docs/architecture/overview.md),
[reverse proxy](docs/access/reverse-proxy.md), [IP plan](docs/network/ip-plan.md).

## Hosts

| Host | Role | Lab address | Tailscale tag | vCPU / RAM / disk | Config |
|---|---|---|---|---|---|
| `pve` (laptop) | Proxmox VE 9.3, NAT + DNAT for the lab, location profiles | `10.27.0.1` | `tag:pve` | i7-10750H, 15 GiB, HDD only ([ADR-0007](docs/architecture/decisions/ADR-0007-storage-hdd-only.md)) | [proxmox/](proxmox/) |
| `auth01` | Authentik (server, worker, PostgreSQL), LDAP outpost | `10.27.0.20` | — (SSH via `pve`) | 2 / 1.5 GB / 10 GB | [auth01/](auth01/) |
| `edge01` | Traefik, CoreDNS (split horizon) | `10.27.0.21` | `tag:edge` | 1 / 1.5 GB / 10 GB | [edge01/](edge01/) |
| `media01` | Jellyfin, Seerr, Radarr, Sonarr, Prowlarr, qBittorrent + gluetun, admin page, join page | `10.27.0.22` | `tag:media` | 2 / 4.5 GB / 28 GB + 300 GB data | [media01/](media01/) |
| `game01` | Minecraft, world map | `10.27.0.23` | `tag:game` | 2 / 3.5 GB / 12 GB | [game01/](game01/) |
| `vps01` | Oracle cloud VM: public entry (HAProxy), Minecraft forward, torrent exit | — | `tag:vps` | ARM `A1.Flex`, 1 OCPU / 6 GB | [oracle/](oracle/) |
| Windows PC | admin workstation, test client | home LAN | admin | — | — |

All VMs run Debian 13 with the same hardening and Docker baseline ([vm-baseline/](vm-baseline/),
[scripts/vm-baseline.sh](scripts/vm-baseline.sh)). Details: [VM inventory](proxmox/vm-inventory.md),
[resource budget](docs/architecture/resource-budget.md).

## What is reachable from where

| Name | Internet (through `vps01`) | Home network | Tailscale |
|---|---|---|---|
| `jollyhome.party` (bare domain) | ✅ redirect to `auth` | ✅ redirect to `auth` | ✅ redirect to `auth` |
| `join` | ✅ no login | ✅ | ✅ |
| `auth` | ✅ (Authentik's admin interface: 403) | ✅ | ✅ |
| `jellyfin`, `requests` | ✅ Authentik login (`hl-media`) first; browser only | ✅ * | ✅ own login only, apps work |
| `mc` | ✅ whitelist | ✅ whitelist | ✅ `group:minecraft` + whitelist |
| `map` | ✅ Authentik login (`hl-map-viewers`) | ✅ Authentik | ✅ Authentik |
| `admin`, `radarr`, `sonarr`, `prowlarr`, `torrent` | ❌ no record, no route | ✅ Authentik, only with the laptop as DNS * | ✅ Authentik |
| SSH, Proxmox UI | ❌ | ❌ | admins only |

\* The home router hands out the public records, so at home a device without Tailscale also takes
the internet path: browsers work, the Jellyfin apps need Tailscale (accepted limit, ADR-0008), and
names without a public record only resolve on a device that uses the laptop (`192.168.0.231`) as DNS.

Full detail, each cell with the layer that decides it and its test:
[zones & access matrix](docs/network/zones-access-matrix.md) (network) and
[identity & access matrix](docs/access/identity-access-matrix.md) (accounts).

## Accounts and groups

Authentik is the only identity provider. Accounts are by invitation only and start with no rights.

| Group | Gives | Assignment equivalent |
|---|---|---|
| `hl-pending` | nothing (new account, waiting for approval) | `pp-pending-players` |
| `hl-media` | Jellyfin and Seerr (also from the internet) | `pp-media-users` |
| `hl-players` | Minecraft (with `group:minecraft` in Tailscale and the whitelist) | `pp-playtesters` |
| `hl-map-viewers` | the world map (every player gets it too) | `pp-map-viewers` |
| `hl-admins` | admin page and download UIs, always with TOTP | `pp-it-admins` |

How someone gets in, changes groups and is removed again (with every layer to touch):
[identity lifecycle](docs/access/identity-lifecycle.md).

## Software

| Component | Version | Where |
|---|---|---|
| Proxmox VE | 9.3.1 | `pve` |
| Authentik (+ LDAP outpost), PostgreSQL | 2026.11.0, 16.11 | `auth01` |
| Traefik, CoreDNS | v3.8.0, 1.15.0 | `edge01` |
| Jellyfin | 12.4 (LDAP Authentication plugin) | `media01` |
| Seerr, Radarr, Sonarr, Prowlarr | v3.5.2, 7.0.3, 4.0.20, 3.1.0 | `media01` |
| qBittorrent in gluetun | 5.3.1, gluetun v3.41.3 | `media01` |
| Minecraft Java (itzg/minecraft-server) | image 2026.11.1, Java 25 | `game01` |
| HAProxy, WireGuard, nftables | Ubuntu packages | `vps01` |

Images are pinned in each `compose.yml`; updates are a change in Git first.

## Status

Chunks 00–15 are built; a few checks the admin runs by hand are still open. Per-chunk status and
done-checks: [roadmap](docs/roadmap.md). Open risks: [risk register](docs/testing/risk-register.md).
Test results: [acceptance tests](docs/testing/acceptance-tests.md).

Next possible steps (not started): monitoring and alerts, off-site backups, HSTS, closing public
SSH on `vps01`.

## Documentation map

**Start here**

| Document | What it is |
|---|---|
| [Architecture overview](docs/architecture/overview.md) | what is built and why, zones, access patterns, host names |
| [Roadmap](docs/roadmap.md) | the build in chunks, each with a done-check and its status |
| [Process log](docs/process/process-log.md) | chronological build story (procesdossier) |
| [Closing answer](docs/process/closing-answer.md) | the assignment's closing question |
| [Assignment](ch11-enterprise-integratieopdracht-student.md) | the original school assignment |

**Architecture and decisions**

| Document | What it is |
|---|---|
| [Decisions index](docs/architecture/decisions/README.md) | all ADRs and design decisions (D-xx), open questions |
| [ADR-0001](docs/architecture/decisions/ADR-0001-personal-adaptation.md) | the assignment adapted to a household |
| [ADR-0002](docs/architecture/decisions/ADR-0002-domain.md) | internal domain `home.arpa` (partly replaced by ADR-0008) |
| [ADR-0003](docs/architecture/decisions/ADR-0003-guest-zone.md) | no guest Wi-Fi; the guest zone is simulated |
| [ADR-0004](docs/architecture/decisions/ADR-0004-oracle-vm.md) | Oracle VM `vps01` as outside node |
| [ADR-0005](docs/architecture/decisions/ADR-0005-static-address-block.md) | smaller DHCP pool for a static block |
| [ADR-0006](docs/architecture/decisions/ADR-0006-portable-lab-network.md) | portable lab: internal NAT network on the host |
| [ADR-0007](docs/architecture/decisions/ADR-0007-storage-hdd-only.md) | all VM storage on the HDD |
| [ADR-0008](docs/architecture/decisions/ADR-0008-public-domain-and-vps-gateway.md) | `jollyhome.party`: HTTPS, public entry and torrent exit through `vps01` |
| [Resource budget](docs/architecture/resource-budget.md) | CPU, RAM and disk per VM and container |

**Network and access**

| Document | What it is |
|---|---|
| [IP plan](docs/network/ip-plan.md) | addresses, networks, Tailscale IPs |
| [Zones & access matrix](docs/network/zones-access-matrix.md) | every allowed and denied flow, with its enforcement point and test |
| [Tailscale policy](docs/access/tailscale-policy.md) | tags, grants, Split DNS, path analysis ([policy.hujson](tailscale/policy.hujson)) |
| [Reverse proxy](docs/access/reverse-proxy.md) | Traefik entrypoints, routes, forward auth, troubleshooting |
| [Identity & access matrix](docs/access/identity-access-matrix.md) | who reaches which service and which layer decides |
| [Identity lifecycle](docs/access/identity-lifecycle.md) | invite → approve → deactivate → delete |
| [vps01](oracle/vps01.md) | Oracle VM setup: public entry, Minecraft forward, torrent exit, offboarding |
| [VM inventory](proxmox/vm-inventory.md) | the Proxmox host and the VMs as built |

**Operations and testing**

| Document | What it is |
|---|---|
| [Installation runbook](docs/operations/installation-runbook.md) | every build step per chunk, with checks, gotchas and rollback |
| [Change & problem log](docs/operations/change-log.md) | every change to the running lab |
| [Incident reports](docs/operations/incident-report.md) | failures, causes and fixes |
| [Acceptance tests](docs/testing/acceptance-tests.md) | test list (IDs per area) and every test record |
| [Risk register](docs/testing/risk-register.md) | risks, mitigations and their status |

## Repository layout

```text
docs/
  architecture/   overview, resource budget, decisions (ADRs)
  network/        IP plan, zones & access matrix
  access/         tailscale policy, reverse proxy, identity-access matrix, identity lifecycle
  operations/     installation runbook, change & problem log, incident report
  process/        process log (procesdossier), closing answer
  testing/        acceptance tests, risk register
proxmox/          VM inventory, host network (interfaces) and firewall (nftables)
vm-baseline/      shared VM hardening + Docker baseline (sshd, nftables, resolved, daemon.json)
auth01/           Authentik compose + blueprints (groups, enrolment, LDAP, forward auth)
edge01/           Traefik (static + dynamic routes) and CoreDNS (zones per view)
media01/          Jellyfin, Seerr, download stack, gluetun, admin page, join page
game01/           Minecraft and the world map
tailscale/        tailnet policy (pasted into the console; group members live only there)
oracle/           vps01: public entry (public-ingress/), Minecraft forward + torrent tunnel rules
                  (mc-forward/), WireGuard (torrent-exit/)
scripts/          host and VM setup, location profiles, Tailscale policy tests
```

**Scripts**

| Script | Does |
|---|---|
| [pve-create-vms.sh](scripts/pve-create-vms.sh) | creates the lab VMs from the Debian 13 template (chunk 02) |
| [pve-net-apply.sh](scripts/pve-net-apply.sh), [pve-net-rollback.sh](scripts/pve-net-rollback.sh) | switches the host network, with a dead-man rollback (chunk 01) |
| [pve-profile.sh](scripts/pve-profile.sh) | switches the host between `home` and `away` (ADR-0006) |
| [vm-baseline.sh](scripts/vm-baseline.sh) | hardens a VM and installs Docker, with a 5-minute rollback (chunk 03) |
| [ts-policy-tests.sh](scripts/ts-policy-tests.sh) | Tailscale reachability tests from the admin PC (chunk 04) |

## Rules for this repo

- No secrets, auth keys, invite links, TOTP seeds, cookies or tokens — ever. `.env` stays local;
  `.env.example` is committed. If a secret leaks: revoke, rotate, log the incident (without the secret).
- No media files, VM images, Docker volumes or Minecraft worlds in Git.
- Small commits; chunk status and done-checks are in the [roadmap](docs/roadmap.md). Milestone
  tags (`chunk-01`, `chunk-02`, …) are planned but not created yet.
- Tailnet policy: when pasting `tailscale/policy.hujson` into the console, keep the console's
  `group:minecraft` members (the Git copy is empty on purpose).
