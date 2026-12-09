# Architecture overview

Status: **draft** — filled in as chunks complete.

## 1. Scenario (personal version)

The household runs a few services for different people:

- **Family** watch media on Jellyfin.
- **Friends** play on a small Minecraft server, sometimes from outside the house.
- **Guests / new people** get a personal, time-limited invite, register, and start with *no* rights
  until the admin approves them.
- **Map viewers** (a subset of friends) can see a generated map of the Minecraft world.
- **Admin** (me) manages everything, with MFA on the admin surfaces.

Core question (unchanged from the assignment): how do you offer different kinds of services
conveniently without assuming that VPN access, a reverse proxy, or a successful login makes the
whole environment safe?

## 2. Role mapping (assignment → personal)

| Assignment role | Personal role | Authentik group | Tailscale |
|---|---|---|---|
| Medewerker (staff) | Family member | `hl-media` | member |
| Externe playtester | Friend who plays | `hl-players` | member + `group:minecraft` |
| Kandidaat-playtester | Invited guest (pending) | `hl-pending` | none or member |
| Kaartgebruiker | Map viewer | `hl-map-viewers` | member |
| IT-beheerder | Admin (me) | `hl-admins` | member + `group:admins` |
| Guest zone | Visitor devices on guest Wi-Fi | — | — |

Group names map 1:1 to the assignment's `pp-*` groups (`pp-media-users` → `hl-media`, etc.), so
every assignment test still has a counterpart. Tests prove that `hl-players` alone gives **no** map
or Jellyfin access.

## 3. Physical and logical layout

```text
                    Internet
                       |
        +--------------+------------------+
        |                                 |
   Any network (home: 192.168.0.0/24)   Oracle VM vps01 (public IP), tag:vps
        |                               443 → HAProxy → Tailscale → edge01:8443 (ADR-0008)
   +----+-----------------+             25565 → Tailscale → game01 (D-10)
   |                      |             WireGuard ← qBittorrent (torrent exit, 15.4)
 Windows PC          Laptop: Proxmox VE (bare metal, portable)
 (admin / test)        vmbr0  outer network, DHCP     Tailscale tag:pve (admin only)
                         |    nftables: NAT out, DNAT 80/443/53 → edge01, 25565 → game01 (home profile)
                       vmbr1  internal lab network 10.27.0.0/24, host = .1
                          |-- auth01   .20  Authentik(+PG, worker), LDAP outpost (no Tailscale)
                          |-- edge01   .21  Traefik, internal DNS, Tailscale   tag:edge
                          |-- media01  .22  Jellyfin, Seerr, Radarr/Sonarr/Prowlarr,
                          |                 qBittorrent, adminapp, join page   tag:media
                          '-- game01   .23  Minecraft, world map, Tailscale    tag:game
```

- The VMs sit on an **internal** network behind the host, so the laptop can move between networks
  without anything inside changing ([ADR-0006](decisions/ADR-0006-portable-lab-network.md)).
  `10.27.0.0/24` plays the role of the assignment's lab network.
- Local users reach the services through the host's outer IP (DNAT, `home` profile); remote users
  through Tailscale. Since chunk 15 `join`, `auth`, `jellyfin`, `requests` and `map` (and the bare domain, a redirect to `auth`) are also on the
  internet through `vps01` (Jellyfin and Seerr behind an Authentik login, `hl-media`; the map behind its `hl-map-viewers` login); everything
  else stays home/Tailscale-only (ADR-0008).
- qBittorrent runs inside gluetun and reaches the internet only through WireGuard to `vps01`, so
  torrent traffic never leaves from the home IP (R-37).
- `edge01` is the trust boundary for **web** traffic, not the default gateway (the host is).
- Every VM is its own Tailscale node with its own tag. **No subnet router, no exit node.**
- Web backends on `auth01`/`media01`/`game01` publish only on their LAN IP and accept only `edge01`
  (enforced with nftables in the `DOCKER-USER` chain — Docker-published ports bypass the normal
  `INPUT` chain).
- Minecraft is the exception: reachable locally via the host's DNAT to `game01`, over Tailscale
  only for `group:minecraft`, and from the internet on the public IP of `vps01`, which forwards
  only TCP 25565 over Tailscale to `game01` (D-10). On every path online-mode + the whitelist
  decide who plays.

## 4. Access patterns (the five demos)

| # | Pattern | Chain |
|---|---|---|
| 1 | Jellyfin | client → (Tailscale/LAN) → Traefik on `edge01` → Jellyfin on `media01` → LDAP bind against the Authentik outpost on `auth01` (D-13, D-16); from the internet: `vps01` → Traefik `public` → Authentik forward auth (`hl-media`) → Jellyfin (15.3) |
| 2 | Minecraft | friend → Tailscale ACL (TCP/25565 only) → `game01` → whitelist; or friend → `vps01` public IP → `mcfwd` DNAT (rate-limited) → Tailscale (`tag:vps → tag:game:25565`) → `game01` → whitelist (D-10) |
| 3 | Admin page | admin → Traefik → forward auth + `hl-admins` + TOTP → adminapp |
| 4 | Join page | anyone → Traefik → static page on `media01` (backend only reachable from `edge01`) |
| 5 | World map | viewer → Traefik → forward auth + `hl-map-viewers` → map container on `game01` |
| 6 | Media request (chunk 14) | family favourites a title in the JellyBridge library (or uses `requests.*`, from the internet behind Authentik) → Seerr (Jellyfin login) → admin approves → Radarr/Sonarr → Prowlarr indexers → qBittorrent (through the tunnel to `vps01`) → hardlink into `library/` → Jellyfin |

## 5. Hostnames

Domain: `jollyhome.party` since chunk 15 (ADR-0008), HTTPS with a wildcard Let's Encrypt certificate. Inside the house and on the tailnet CoreDNS answers it with internal addresses (split horizon); `*.home.arpa` (ADR-0002) still redirects to the same name on the new domain.

| Service | Hostname |
|---|---|
| Jellyfin | `jellyfin.jollyhome.party` |
| Authentik | `auth.jollyhome.party` |
| Admin app | `admin.jollyhome.party` |
| Join page | `join.jollyhome.party` |
| World map | `map.jollyhome.party` |
| Requests (Seerr) | `requests.jollyhome.party` |
| Download admin UIs | `radarr` `sonarr` `prowlarr` `torrent` `.jollyhome.party` (hl-admins + TOTP) |
| Minecraft | `mc.jollyhome.party` → `game01` |

## 6. Security zones

| Zone | Contents | Where it lives |
|---|---|---|
| Family (Staff) | family devices | home LAN / tailnet members |
| Admin (IT) | Windows PC | home LAN / tailnet `group:admins` |
| Identity | Authentik, LDAP outpost | `auth01` (since chunk 14) |
| Media services | Jellyfin, Seerr, download stack, adminapp, join page | `media01` |
| Game | Minecraft, map backend | `game01` |
| Management | Proxmox UI, SSH, Authentik admin, Traefik dashboard | Proxmox host (`tag:pve`) + all VMs |
| Guest | untrusted devices | simulated: `vps01` outside, non-admin LAN device inside (ADR-0003) |
| DMZ/edge | Traefik, internal DNS | `edge01` |

Flows between zones: [zones-access-matrix.md](../network/zones-access-matrix.md).
