# IP plan

Design: [ADR-0006](../architecture/decisions/ADR-0006-portable-lab-network.md). VMs live on an
internal network behind the Proxmox host; only the host touches the outer network.

## Outer network (changes with location)

| Location | Subnet | Gateway | Host address | Profile |
|---|---|---|---|---|
| Home | `192.168.0.0/24` | `192.168.0.1` | DHCP (currently `.231`; optional router reservation) | `home` (DNAT on) |
| Elsewhere | whatever DHCP gives | — | DHCP | `away` (DNAT off) unless trusted |

The home router's DHCP pool (`.2–.254`) stays as it is (ADR-0005 superseded).
The guest Wi-Fi is not used (ADR-0003).

## Internal lab network (fixed)

`vmbr1`, `10.27.0.0/24`, no physical port.

The range is free to choose because nothing outside the laptop ever sees it. The one rule: it must
**not overlap any network the host itself is connected to or routes to**. The host sits on both
sides (`vmbr0` outside, `vmbr1` inside) and decides per packet which side an address lives on.
If the outer network were `10.20.0.0/16` (school) and the inner `10.20.27.0/24`, the host would
send replies for school machines in `10.20.27.x` into `vmbr1`, and they would never arrive.
So we avoid:

| Range | Why |
|---|---|
| `10.20.0.0/16` | school lab network, where the laptop may be plugged in |
| `192.168.0.0/24`, `192.168.1.0/24` | home and most consumer routers |
| `172.16.0.0/12` | Docker's default bridge/address pools inside the VMs |
| `100.64.0.0/10` | Tailscale addresses |

`10.27.0.0/24` is arbitrary within those rules: easy to recognise, and unlikely to be in use
anywhere the laptop goes.

| Host | Internal IP | Tailscale IP | Tag | Notes |
|---|---|---|---|---|
| Proxmox host | `10.27.0.1` (gateway) + outer DHCP | `<ts-pve>` | `tag:pve` | NAT/DNAT, admin-only 22/8006 |
| `auth01` | `10.27.0.20` | — | — | Authentik + LDAP outpost (chunk 14, D-16); no Tailscale, admin SSH via `pve` |
| `edge01` | `10.27.0.21` | `<ts-edge01>` | `tag:edge` | Traefik, DNS |
| `media01` | `10.27.0.22` | `<ts-media01>` | `tag:media` | Jellyfin, Seerr + download stack (D-17) |
| `game01` | `10.27.0.23` | `<ts-game01>` | `tag:game` | Minecraft |
| spare | `10.27.0.24–.29` | | | |
| Windows PC | home DHCP | `<ts-pc>` | (user device) | admin workstation |
| `vps01` (Oracle) | public IP (redacted), VNIC `10.0.0.189` | `<ts-vps01>` | `tag:vps` | public Minecraft entry (D-10), outside test node |

VMs use gateway `10.27.0.1` and DNS `9.9.9.9 1.1.1.1`; since chunk 05 only `*.home.arpa` goes to
CoreDNS on `edge01` (`10.27.0.21`), so an `edge01` outage never breaks updates or image pulls.

## Internal DNS names (chunk 05, `edge01/dns/*.zone`)

One name, three answers depending on where the question comes from:

| Name | tailnet view (100.64.0.0/10) | lab view (10.27.0.0/24) | local view (via host DNAT) |
|---|---|---|---|
| `jellyfin` `auth` `admin` `join` `map` `requests` `radarr` `sonarr` `prowlarr` `torrent` | `<ts-edge01>` (edge01) | `10.27.0.21` | `192.168.0.231` |
| `mc` | `<ts-game01>` (game01) | `10.27.0.23` | `192.168.0.231` |
| `pve` | `<ts-pve>` | `10.27.0.1` | `192.168.0.231` |
| `edge01` `media01` `game01` | Tailscale IPs | `10.27.0.2x` | — (not published) |
| `auth01` | — | `10.27.0.20` | — |

## Port forwards on the host (`home` profile only)

| Outer | → Internal | Purpose |
|---|---|---|
| TCP 80 (443 later) | `10.27.0.21` | Traefik — local web access |
| UDP/TCP 53 | `10.27.0.21` | internal DNS for local clients |
| TCP 25565 | `10.27.0.23` | Minecraft — local play |

Nothing else is forwarded.

## What counts as "public" here

The assignment's "public lab range" maps to: **any client on the network the laptop is plugged
into (at home `192.168.0.0/24`), reaching the host's outer IP, and `vps01` over Tailscale**,
without an Authentik login. Nothing is published on the real internet in the minimum scope.

Public IPs are written as `x.x.x.x` (redacted) in Git.
