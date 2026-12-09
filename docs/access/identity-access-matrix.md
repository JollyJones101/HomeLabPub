# Identity and access matrix

Who gets what, and which layer decides. The network view (zones, ports) is in
[zones-access-matrix.md](../network/zones-access-matrix.md). How accounts move between groups is
in [identity-lifecycle.md](identity-lifecycle.md). Group and app definitions are code:
[homelab.yaml](../../auth01/authentik/blueprints/homelab.yaml),
[jellyfin-ldap.yaml](../../auth01/authentik/blueprints/jellyfin-ldap.yaml),
[forward-auth.yaml](../../auth01/authentik/blueprints/forward-auth.yaml),
[policy.hujson](../../tailscale/policy.hujson).

## 1. Identities

| Identity | Where it lives | Purpose | Test identity |
|---|---|---|---|
| Guest (no account) | — | reads the join page | — |
| `hl-pending` | Authentik | new account after an invitation; no rights | `t-guest` |
| `hl-players` | Authentik (+ Tailscale `group:minecraft` + whitelist, granted separately) | friends who play | `t-player` |
| `hl-media` | Authentik | family: Jellyfin | `t-family` |
| `hl-map-viewers` | Authentik | may see the world map | `t-mapper` |
| `hl-admins` | Authentik (+ TOTP device) | the lab admin app | `t-admin` |
| Authentik superuser | Authentik `authentik Admins` | administers Authentik itself: the admin's personal account only (`akadmin` deactivated) | — |
| Tailnet admin | Tailscale (`autogroup:admin`) | SSH to all nodes, Proxmox UI | the admin |
| `labadmin` | each VM (key only, `AllowGroups`) | VM administration | — |
| Jellyfin local admin | Jellyfin (own provider) | setup and break-glass when Authentik is down; never used for watching (R-40, done 2026-12-08) | — |
| `svc-jellyfin-ldap` | Authentik service account | Jellyfin's LDAP searches only | — |
| Outpost tokens | Authentik (LDAP outpost, embedded proxy outpost) | outposts talk to Authentik | — |

The `t-*` test users were deleted by the admin on 2026-12-08 (checked on `auth01`: no `t-*` user
left). Recreate them as in [identity-lifecycle.md §4](identity-lifecycle.md#4-test-identities-chunk-10)
before repeating a test that names one.

## 2. Matrix: who reaches which service

✅ allowed · ❌ denied · — not applicable. A cell shows the result, the deciding layer and the test.

Two ways in (ADR-0008): **home / tailnet** (Traefik `websecure`, the columns below unless marked)
and **internet** (`vps01` → Traefik `public`). From the internet only `join`, `auth`, `jellyfin`,
`requests` and `mc` exist (plus the bare domain, which only redirects to `auth`); the map is public behind the same Authentik login (`hl-map-viewers`) as at home; the admin app and the download UIs have no public DNS record,
no HAProxy entry and no public route, whatever the account. On the public entrypoint Authentik's
admin interface (`/if/admin`) always gets 403.

| Identity ↓ / Service → | Join page | Jellyfin (home / tailnet) | Jellyfin + Seerr from the internet | World map | Admin app | Authentik admin | Minecraft | SSH / Proxmox |
|---|---|---|---|---|---|---|---|---|
| Guest, no account (LAN, tailnet or internet) | ✅ TRF, no login (WEB-01) | ❌ no account (JEL-02) | ❌ Authentik login first, backend never reached (15.3 gate, Seerr public) | ❌ login required (IAM-02) | ❌ login required (IAM-02) | ❌ | LAN and public IP (`vps01`): ❌ whitelist (MC-04); tailnet: ❌ TS (MC-02) | ❌ TS + host firewall (SEC-01) |
| `hl-pending` | ✅ | ❌ LDAP search filter (IAM-05) | ❌ binding `hl-media` (15.3 gate) | ❌ group binding (IAM-05) | ❌ group binding (IAM-05) | ❌ RBAC 403 (IAM-05) | ❌ no TS group, no whitelist | ❌ (SEC-02) |
| `hl-players` | ✅ | ❌ LDAP (JEL-02, VPN-04) | ❌ binding `hl-media` | ❌ group binding (MAP-02) | ❌ group binding (SEC-02) | ❌ | ✅ TS `group:minecraft` + whitelist (VPN-02, MC-01), or public IP via `vps01` + whitelist (MC-03) | ❌ (SEC-02, VPN-04) |
| `hl-media` | ✅ | ✅ LDAP bind (JEL-01, VPN-01) | ✅ Authentik password (no TOTP), then the app's own login; browser only, apps need Tailscale (admin on 4G, 2026-12-08) | ❌ group binding (MAP-02) | ❌ group binding (SEC-02) | ❌ | ❌ TS (VPN-03) | ❌ (SEC-02) |
| `hl-map-viewers` | ✅ | ❌ LDAP | ❌ binding `hl-media` | ✅ forward auth (MAP-01), also from the internet | ❌ group binding (IAM-01) | ❌ | ❌ TS | ❌ |
| `hl-admins` **with** TOTP | ✅ | only with `hl-media` | only with `hl-media` | only with `hl-map-viewers` (MAP-02) | ✅ forward auth + step-up (IAM-01), home / tailnet only | only as superuser | only with TS group + whitelist | tailnet admin only |
| `hl-admins` **without** TOTP | ✅ | as above | as above | as above | ❌ step-up denies (IAM-01) | ❌ | as above | as above |
| Deactivated account | ✅ | ❌ new login at once; open session until the Jellyfin step (IAM-06, R-30) | ❌ new login at once; an open Authentik session ends when its sessions are deleted, else within 24 h | ❌ new login; an already open map session: not tested yet | ❌ new login; open session: not tested yet | ❌ | separately: TS + whitelist (IAM-06) | ❌ |

Combined roles add up. The admin's personal account is in `hl-admins`, `hl-map-viewers` and
`hl-media` and is the only Authentik superuser. Membership of one group never implies another:
the assignment's check that `hl-players` alone gives no map or Jellyfin access is MAP-02/JEL-02.
In practice every player gets `hl-players` **and** `hl-map-viewers` when approved (admin,
2026-12-08); the groups stay separate so the assignment's rule and MAP-02 still hold.

### Request and download services (chunk 14, D-17)

| Identity ↓ / Service → | Seerr (`requests.*`) / JellyBridge favourites | Radarr, Sonarr, Prowlarr, qBittorrent UIs |
|---|---|---|
| Guest, `hl-pending`, `hl-players`, `hl-map-viewers` | ❌ from the internet the Authentik gate (`hl-media`) comes first; at home / on the tailnet Seerr logs in with the Jellyfin account, so LDAP `hl-media` decides (DL-01) | ❌ forward auth: group binding (DL-02); no public route |
| `hl-media` | ✅ request (from the internet after the Authentik login); the admin approves before anything downloads (Seerr default permissions) | ❌ group binding (DL-02) |
| `hl-admins` with TOTP | as `hl-media` if also in it; Seerr admin = Jellyfin's local admin | ✅ forward auth + step-up (DL-02) |
| Anything on the lab network except `edge01` | ❌ `backend_guard` (DL-03) | ❌ `backend_guard` (DL-03) |

The Authentik tile "Requests (Seerr)" is only a bookmark (no provider), bound to `hl-media` so it
shows for the people who can use it. It grants nothing: Seerr's own Jellyfin login decides.

## 3. What each layer decides

| Layer | Decides | Does **not** decide |
|---|---|---|
| Tailscale policy | reaching `edge01` (web/DNS) for members; `game01:25565` for `group:minecraft`; SSH/Proxmox for admins; `vps01` only to `edge01:8443` and `game01:25565` | any web-app access |
| HAProxy on `vps01` | which names reach `edge01` from the internet (SNI allow-list: `join`, `auth`, `jellyfin`, `requests`, `map` and the bare domain, which only redirects to `auth`); connection limits per IP | who someone is |
| Host firewall / profiles | LAN reaches only 80, 53, 25565 (`home`); management Tailscale-only (INC-02) | who someone is |
| Traefik | which backend a host name goes to; which routes exist on the public entrypoint (and forward auth on public Jellyfin/Seerr); strips client identity headers; rate limit on `public` | identity or rights (it trusts only Authentik's answer) |
| Authentik flows | who you are (password, TOTP); enrollment only by invitation | which app you get (that's the bindings) |
| Authentik app bindings | `hl-media` → Jellyfin LDAP and the public Jellyfin/Seerr gates, `hl-map-viewers` → map (home and internet), `hl-admins` → admin app and download UIs | — |
| Admin step-up flow | fresh TOTP for every new admin-app session | — |
| Jellyfin | its own sessions; local admin (setup/break-glass only, R-40); no admin rights via LDAP | — |
| Seerr | requests and who may approve them (admin only) | who may log in (the Jellyfin/LDAP check, and the Authentik gate from the internet) |
| Minecraft | online-mode account + whitelist; RCON off. On the public path (`vps01`) this is the only gate | network reach (Tailscale / LAN / `vps01` forward) |
| VM SSH | key + `AllowGroups`, from admins only | — |

## 4. Service accounts and secrets (where, not what)

| Account / secret | Scope | Stored |
|---|---|---|
| `svc-jellyfin-ldap` app password | LDAP search on provider `jellyfin-ldap` only (role `jellyfin-ldap-search`) | Jellyfin config volume, 0600 (R-31) |
| LDAP outpost token | outpost API for `ldap-jellyfin` | `auth01/.env` (`AK_LDAP_TOKEN`; `media01` until chunk 14) |
| Authentik secret key, PostgreSQL password | Authentik internals | `auth01/.env` (`media01` until chunk 14) |
| qBittorrent WebUI password | Radarr/Sonarr → qBittorrent | `media01:/opt/homelab/media01/secrets/qbittorrent.pass` (0600) and the two apps' databases |
| Radarr/Sonarr/Prowlarr API keys | Prowlarr ↔ *arr, Seerr → *arr, JellyBridge → Seerr (Seerr key) | each app's `config.xml` / `settings.json` under `/var/lib/homelab/<app>` (owned by the app UID) |
| Cloudflare API token (Zone → DNS → Edit, this zone only) | Let's Encrypt DNS-01 + DNS records | `edge01/.env` (`CF_DNS_API_TOKEN`) |
| Let's Encrypt account key + certificates | wildcard `*.jollyhome.party` | Docker volume `traefik-acme` on `edge01` (`acme.json`, 0600) |
| WireGuard keys of the torrent tunnel | `media01` ↔ `vps01` (15.4) | `media01:/opt/homelab/media01/secrets/wg-torrent.conf`, `vps01:/etc/wireguard/wg0.key` |
| Jellyfin, Authentik admin passwords + TOTP | admin | the admin's password manager |

Nothing in this table is in Git (repo scan, chunk 13).
