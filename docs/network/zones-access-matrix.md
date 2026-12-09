# Zones & access matrix

Draft from the design; each row gets verified by its test ID. Everything not listed is **denied by
omission**.

Enforcement points: **TS** = Tailscale policy · **NFT** = nftables on the VM (`DOCKER-USER` for
container ports) · **HOST** = nftables NAT/forward on the Proxmox host (ADR-0006) ·
**TRF** = Traefik routing · **AK** = Authentik (LDAP outpost for Jellyfin / forward auth) ·
**APP** = application (whitelist, Jellyfin) · **SSH** = keys + `AllowGroups` · **HAP** = HAProxy on
`vps01` (SNI allow-list) · **OCI** = Oracle security list · **VPS** = nft table `mcfwd` on `vps01` ·
**GT** = gluetun kill switch on `media01`.

| # | Source | Destination | Proto/port | Action | Reason | Enforcement | Test |
|---|---|---|---|---|---|---|---|
| 1 | Any tailnet member | `edge01` | TCP 80/443, UDP+TCP 53 | allow | entry to web + DNS; no app rights yet | TS | VPN-01, DNS-01 |
| 2 | Local clients (outer network) | host outer IP → `edge01` | TCP 80/443, UDP+TCP 53 | allow (`home` profile only) | local entry to web + DNS | HOST DNAT + NFT | PRX-01, WEB-01 |
| 3 | `edge01` | `media01` | TCP 8096, join, Authentik, adminapp ports | allow | Traefik → backends | NFT | PRX-01, WEB-02 |
| 4 | `edge01` | `game01` | TCP map port | allow | Traefik → map backend | NFT | MAP-01 |
| 5 | Anyone except `edge01` | `media01` | TCP 8096 | deny | Jellyfin only via Traefik | NFT + TS | PRX-02 |
| 6 | Anyone except `edge01` | `media01`/`game01` | join / map backend ports | deny | backends not directly reachable | NFT + TS | WEB-02, MAP-03, PRX-03 |
| 7 | Authentik server/worker | PostgreSQL | TCP 5432 (Docker net only) | allow | IdP database | Docker network | PRX-03 |
| 8 | Anything else | PostgreSQL | TCP 5432 | deny | not published on host | Docker network | PRX-03 |
| 9 | Local clients (outer network) | host outer IP → `game01` | TCP 25565 | allow (`home` profile only) | local play | HOST DNAT + NFT + APP whitelist | MC-01 |
| 10 | `group:minecraft` | `tag:game` | TCP 25565 | allow | remote play | TS + APP whitelist | VPN-02, MC-01 |
| 11 | Other tailnet members | `tag:game` | TCP 25565 | deny | media-only users don't play | TS | VPN-03, MC-02 |
| 12 | Anyone | `game01` | TCP 25575 (RCON) | deny | RCON disabled | config + NFT | MC-02 |
| 13 | `group:admins` / admin PC | all VMs + Proxmox (`tag:pve`) | TCP 22, 8006 | allow | management | TS + NFT + SSH | MGT-01 |
| 14 | Family / players / guests | all VMs + Proxmox | TCP 22, 8006 | deny | no management for users | TS + NFT + SSH | SEC-02, VPN-04 |
| 15 | Non-admin LAN device (inside guest) | VM management + backend ports | any | deny | untrusted devices; no guest Wi-Fi (ADR-0003) | NFT + SSH | SEC-01 |
| 16 | Tailnet member via Traefik | `jellyfin.*` | HTTP | allow only `hl-media` | app authorisation | AK + APP | JEL-01, JEL-02 |
| 17 | Tailnet member or internet (row 25) via Traefik | `map.*` | HTTP | allow only `hl-map-viewers` (admins join the group if they need it) | group-bound | AK forward auth | MAP-01, MAP-02 |
| 18 | Tailnet member via Traefik | `admin.*` | HTTP | allow only `hl-admins` + TOTP | step-up MFA | AK forward auth | IAM-01 |
| 19 | Anyone | `join.*` | HTTP | allow, no login | public front-end | TRF | WEB-01 |
| 20 | Oracle VM (`tag:vps`) | any VM, except rows 23 and 25 | any | deny | outside node gets nothing else | TS | SEC-01 (external variant) |
| 21 | Any tailnet member | Traefik dashboard | HTTP | deny unless admin auth | management surface | TRF + AK | PRX-03 |
| 22 | Local clients (outer network) | host outer IP, any port not in rows 2/9 (incl. 8096, 22 to VMs, backends) | any | deny — not forwarded | only web, DNS and Minecraft are published locally | HOST | PRX-02, PRX-03 |
| 23 | Internet → `vps01` public IP, forwarded by `vps01` (`tag:vps`) | `game01:25565` | TCP | allow, rate-limited per source IP | public Minecraft entry (D-10); online-mode + whitelist decide who plays | OCI security list + `mcfwd` on `vps01` + TS + whitelist | MC-03, MC-04 |
| 23 | Local clients, `away` profile | host outer IP | 80, 53, 25565 | deny — DNAT off | don't expose services on untrusted networks | HOST | SEC-01 (away variant) |
| 24 | VMs (`10.27.0.0/24`) | internet | any outbound | allow (masquerade) | updates, Tailscale, image pulls | HOST | — |
| 25 | Internet → `vps01:443` (HAProxy, TLS passed through) | `edge01:8443` (Traefik `public`, PROXY protocol) | TCP | allow only SNI `join`, `auth`, `jellyfin`, `requests`, `map` and the bare domain (redirect to `auth`); connection limits per IP | public web entry (ADR-0008, 15.2) | OCI + HAP + TS (`tag:vps → tag:edge:8443`) + NFT (`20-web.nft`: 8443 only from `vps01`) + TRF | 15.2 public entry, sweep 2026-12-08 |
| 26 | Internet via row 25 | `jellyfin.*`, `requests.*` | HTTPS | allow only `hl-media` after an Authentik login, then the app's own login; rate-limited | public media, browser only (15.3) | AK forward auth + APP | 15.3 gate, Seerr public |
| 27 | Internet via row 25 | `admin.*`, download UIs; `auth.*/if/admin` | HTTPS | deny (no public DNS, refused by HAProxy, 404 with a forged Host; Authentik admin 403) | admin surfaces stay home/Tailscale-only | HAP + TRF | 15.2 public entry, sweep 2026-12-08 |
| 28 | Internet → `vps01` public IP | TCP 80 | HTTP | redirect to HTTPS for the public names, else 404 | — | HAP | sweep 2026-12-08 |
| 29 | qBittorrent (in gluetun on `media01`) | internet | any | allow only through WireGuard to `vps01` (SNAT there); tunnel down → nothing | torrents off the home IP (R-37, 15.4) | GT + VPS + OCI (UDP 51820) | DL-06 |
| 30 | Internet → `vps01` | qBittorrent peer port | TCP+UDP 51413 | allow, DNAT through the tunnel | incoming peers | OCI + VPS | DL-06 |
| 31 | Torrent tunnel (`wg0` on `vps01`) | private ranges, Oracle VCN and metadata, tailnet, `vps01` itself | any | deny | the tunnel reaches only the internet | VPS (`no_tunnel4`, input chain) | DL-06 |
