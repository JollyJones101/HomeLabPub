# Reverse proxy (Traefik on `edge01`)

Traefik is the only normal entry point for the web apps (assignment §6.5). Config:
[traefik.yml](../../edge01/traefik/traefik.yml) (static) and
[dynamic/](../../edge01/traefik/dynamic/) (routes, services, middlewares), deployed by
[edge01/compose.yml](../../edge01/compose.yml). Build steps: runbook chunks 08–12 and 15.

## 1. Where clients come from

Since chunk 15 (ADR-0008) some names are on the internet, through `vps01`. Which names a
client reaches depends on the entrypoint it lands on.

| Client side | Path to Traefik | Entrypoint | Who |
|---|---|---|---|
| Home LAN `192.168.0.0/24` (treated as the guest outside, ADR-0003) | host DNAT `192.168.0.231:80/443` → `10.27.0.21:80/443` (profile `home` only) | `web` (redirect only), `websecure` | home devices that use the laptop as DNS |
| Tailnet | `edge01`'s Tailscale IP `:80/443` (policy: members → `tag:edge` TCP 80/443, DNS 53) | `web`, `websecure` | invited Tailscale users |
| Lab VMs `10.27.0.0/24` | `10.27.0.21:80/443` directly | `web`, `websecure` | the VMs themselves |
| Internet | `vps01` public IP `:443` → HAProxy (SNI allow-list, TLS untouched) → Tailscale → `edge01:8443` with the PROXY protocol | `public` | anyone; only `join`, `auth`, `jellyfin`, `requests`, `map` and the bare domain (redirect to `auth`) |

`websecure` serves every route (PRX-01). `public` accepts the PROXY protocol only from `vps01`
(`trustedIPs`, and `20-web.nft` lets only `vps01` reach 8443) and has routes only for the public
names, so a forged Host header for `admin` or `radarr` gets 404 there. Names resolve per client
through the CoreDNS views (ADR-0006, DNS-01); Cloudflare has public records only for the public
names. Home devices that ask the home router get the public record and take the internet path
(ADR-0008): fine in a browser, but the Jellyfin apps then meet the Authentik page and need
Tailscale.

## 2. Static vs. dynamic config

| File | Holds | Reload |
|---|---|---|
| `traefik.yml` (static) | entrypoints `web :80` (redirect only), `websecure :443`, `public :8443` (PROXY protocol from `vps01`, rate limit) and `ping 127.0.0.1:8082`; wildcard certificate from Let's Encrypt (DNS-01, Cloudflare); file provider; no Docker provider (no socket); dashboard **off**; access log (JSON); `aliasHeadersStrategy: delete` | container restart |
| `dynamic/middlewares.yml` | `security-headers`, `csp-static`, `public-ratelimit`, `deny-public`, `strip-identity`, `authentik` (forwardAuth) | live (file watch) |
| `dynamic/redirects.yml` | port 80 → HTTPS; old `*.home.arpa` → the same name on `jollyhome.party` | live |
| `dynamic/apex.yml` | the bare domain `jollyhome.party` → `https://auth.jollyhome.party/` (302, path dropped) | live |
| `dynamic/{join,jellyfin,auth,admin,map,requests}.yml` | one file per host: router(s) + service with health check | live |
| `dynamic/downloads.yml` | the four download admin UIs (chunk 14) | live |

Host names use `{{ env "DOMAIN" }}` (`jollyhome.party` since chunk 15, ADR-0008), so the routes
follow one `.env` value; the certificate domains in `traefik.yml` and the `external_host` values in
the Authentik blueprint name the domain directly.
Copy `middlewares.yml` before files that use its middlewares: the watcher reloads half-written
files for a moment (chunk 12).

## 3. Routes

| Host | Router(s) and priority | Entrypoints | Middlewares (after `security-headers` on the entrypoint) | Backend | Protection | Tests |
|---|---|---|---|---|---|---|
| `jollyhome.party` (bare) | `apex` | `websecure`, `public` | `apex-to-auth` (redirect, no backend) | — (`noop@internal`) | none; only sends visitors to `auth` | apex redirect 2026-12-08 |
| `join.*` | `join` | `websecure`, `public` | `csp-static` | `media01:8080` (nginx, static) | none; public on purpose | WEB-01, WEB-02 |
| `jellyfin.*` | `jellyfin` | `websecure` | — | `media01:8096` | Jellyfin login, checked against Authentik over LDAP (`hl-media`, D-13) | JEL-01/02, VPN-01, PRX-02 |
| `jellyfin.*` | `jellyfin-public-outpost` (200) → Authentik; `jellyfin-public` (100) | `public` | `strip-identity`, `authentik` | `media01:8096` | Authentik forward auth (`hl-media`, password only), then Jellyfin's login (15.3) | 15.3 gate |
| `auth.*` | `auth`; `auth-public-admin` (100, `PathPrefix(/if/admin)`) | `websecure`, `public`; the admin router `public` only | `auth-public-admin`: `deny-public` (403) | `auth01:9000` (Authentik server; on `media01` until chunk 14, D-16) | Authentik's own flows; admin API for superusers only; admin interface not on the internet | IAM-03/04/05, 15.2 |
| `requests.*` | `requests` | `websecure` | — | `media01:5055` (Seerr) | Seerr's own login with the Jellyfin account (LDAP → `hl-media`), D-17 | DL-01 |
| `requests.*` | `requests-public-outpost` (200) → Authentik; `requests-public` (100) | `public` | `strip-identity`, `authentik` | `media01:5055` | Authentik forward auth (`hl-media`), then Seerr's login | Seerr public |
| `radarr.*` `sonarr.*` `prowlarr.*` `torrent.*` | `<name>-outpost` (200) → Authentik; `<name>` (100) | `websecure` | `strip-identity`, `authentik` | `media01:7878 / 8989 / 9696 / 8090` | forward auth: `hl-admins` + TOTP step-up; the apps' own login is off (R-38) | DL-02, DL-03 |
| `admin.*` | `admin-outpost` (200): `PathPrefix(/outpost.goauthentik.io/)` → Authentik; `admin` (100) | `websecure` | `strip-identity`, `authentik` | `media01:8081` (admin page) | forward auth: `hl-admins` + TOTP step-up | IAM-01, IAM-02 |
| `map.*` | `map-outpost` (200) → Authentik; `map` (100) | `websecure`, `public` | `strip-identity`, `authentik` | `game01:8080` (static map) | forward auth: `hl-map-viewers` | MAP-01/02/03 |

**Outpost path priority:** the login callback `/outpost.goauthentik.io/…` must reach Authentik
and must not go through forward auth itself. Its router has the longer rule and an explicit
higher priority (200 vs 100), so it always wins on the same host.

## 4. Identity headers and forward auth

1. `strip-identity` deletes every `X-authentik-*`, `Remote-User` and `X-Forwarded-User` header the
   client sent. Without it, forwardAuth would only overwrite the headers Authentik returns and pass
   the rest through.
2. `aliasHeadersStrategy: delete` drops spellings such as `X_authentik_username` that a backend
   could read as the same header.
3. `authentik` (forwardAuth) asks `http://10.27.0.20:9000/outpost.goauthentik.io/auth/traefik`
   with `trustForwardHeader: false` (`10.27.0.20` since chunk 14): Authentik picks the provider from Traefik's own
   `X-Forwarded-Host`, not the client's. Only `X-authentik-username/-groups/-name/-uid` go on
   to the backend.
4. Non-2xx answers (302 to the login, 403 "Permission denied") go back to the client; the
   backend is never called. Authentik down → 500 within 1 ms (FAIL-01, INC-01).

Spoofing tests: IAM-02 (no session, with a session, aliased names) and MAP-03.

## 5. Backends only via Traefik

| Backend | Published on | Guard |
|---|---|---|
| join 8080, admin 8081, Jellyfin 8096, Seerr 5055, Radarr 7878, Sonarr 8989, Prowlarr 9696, qBittorrent 8090 | `10.27.0.22` (vmbr1 only, not the tailnet IP) | `backend_guard` on `media01`: new DNATed connections only from `10.27.0.21` |
| Authentik 9000 | `10.27.0.20` (`auth01`) | `backend_guard` on `auth01`, per port: 9000 only from `edge01` |
| LDAP outpost 3389 (not a web backend) | `10.27.0.20` | same guard: 3389 only from `media01` (Jellyfin), R-36 |
| map 8080 | `10.27.0.23` | same guard on `game01` |
| PostgreSQL | not published (internal Docker network on `auth01`) | — |

Docker-published ports bypass the VM's input filter (R-20), so the guard hooks FORWARD. When a
container is down, `edge01` gets a TCP reset instead of silence (INC-01). Tests: PRX-02, PRX-03,
WEB-02, MAP-03.

## 6. Jellyfin specifics

- WebSockets: work through Traefik v3 without extra config (live sync, remote control).
- Forwarded headers: Jellyfin trusts `X-Forwarded-For` only from `edge01`
  (`KnownProxies = 10.27.0.21` in [network.xml](../../media01/jellyfin/network.xml)), so it sees
  real client IPs and nobody else can fake them.
- `JELLYFIN_PublishedServerUrl = https://jellyfin.${DOMAIN}` (what apps are told to use).
- Apps (TV, phone) cannot pass the Authentik page on the public path, so they work only where the
  name resolves to `edge01` directly: over Tailscale, or at home with the laptop as DNS (ADR-0008).

## 7. Headers, dashboard, logging

- **Security headers** on every entrypoint: `nosniff`, `X-Frame-Options: DENY`,
  `Referrer-Policy`, `Permissions-Policy`; `Server`/`X-Powered-By` removed. Strict CSP only on the
  join page (`csp-static`): Jellyfin and Authentik need inline scripts, so a global CSP would
  break them. No HSTS header yet (sweep finding 2, 2026-12-08; deferred by the admin).
- **Rate limit** on `public` only: 20 requests/s per visitor IP, burst 100 (`public-ratelimit`),
  plus HAProxy's connection limits on `vps01`.
- **Dashboard:** `api.dashboard: false`; no API entrypoint (PRX-03).
- **Access log:** JSON, with `RequestPath` and all headers **dropped**. Jellyfin puts `api_key=…`
  in query strings, and headers carry cookies. Kept: time, host, method, router, service, status,
  size, duration, client IP.

## 8. Troubleshooting a route

Work down the chain one layer at a time (INC-01 used this order):

```bash
# 1. DNS: what does this client get?
nslookup jellyfin.jollyhome.party   # tailnet: <ts-edge01>, laptop DNS at home: 192.168.0.231, lab: 10.27.0.21, else vps01's public IP
# 2. Traefik reachable and routing? (bypasses DNS)
curl -sI --resolve jellyfin.jollyhome.party:443:10.27.0.21 https://jellyfin.jollyhome.party/
#    public path, from vps01 (no port in the Host header, or Authentik answers 404):
#    curl -sI --haproxy-protocol --resolve jellyfin.jollyhome.party:8443:<ts-edge01> \
#         -H "Host: jellyfin.jollyhome.party" https://jellyfin.jollyhome.party:8443/
# 3. Which router/status? (edge01)
sudo docker compose logs --since 5m traefik | grep '"RequestHost":"jellyfin'
#    404 = no router matched (host/rule), 502/503 = backend down or unhealthy, 500 on admin/map = forward auth unreachable
# 4. Config errors after an edit
sudo docker compose logs --since 5m traefik | grep -E 'ERR|level=error'
# 5. Backend itself (from edge01 only; the guard blocks others)
curl -s -o /dev/null -w '%{http_code}\n' http://10.27.0.22:8096/health
# 6. Auth decision: Authentik → Events → Logs (login, authorize_application, policy denials)
```
