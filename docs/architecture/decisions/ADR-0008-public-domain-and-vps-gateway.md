# ADR-0008 — `jollyhome.party`: HTTPS, public entry and torrent exit through `vps01`

- Date: 2026-12-08
- Status: accepted (admin, 2026-12-08)
- Supersedes: the "home.arpa only" part of [ADR-0002](ADR-0002-domain.md); extends D-10

## Context

The admin bought `jollyhome.party` (DNS at Cloudflare) and wants:

1. the applications reachable from the internet by name (`jellyfin.jollyhome.party`, …), not
   only at home and over Tailscale;
2. torrent traffic to leave from `vps01` instead of the home IP (R-37).

The laptop moves between networks (ADR-0006), so the home router cannot be the public entry.
`vps01` already has a fixed public IP and forwards Minecraft over Tailscale (D-10).

## Decision

**Names and certificates**

- `jollyhome.party` replaces `home.arpa` as `DOMAIN`. Same host names (`jellyfin`, `auth`,
  `requests`, `join`, `admin`, `map`, `radarr`, `sonarr`, `prowlarr`, `torrent`, `mc`).
  `*.home.arpa` keeps working for a while as an HTTP redirect to the new names.
- One **wildcard certificate** (`jollyhome.party` + `*.jollyhome.party`) from Let's Encrypt with
  the **DNS-01** challenge on Cloudflare. The API token is scoped to *Zone → DNS → Edit* on this
  zone only and lives only in `.env` on `edge01`. Certificate Transparency logs then show the
  wildcard, not the individual service names.
- **Split horizon**: CoreDNS on `edge01` answers `jollyhome.party` with internal addresses (same
  three views as before); Tailscale Split DNS sends `jollyhome.party` to `edge01`. Public DNS at
  Cloudflare only gets the names that are meant to be public, all **DNS only** (grey cloud).
  Never the Cloudflare proxy or Tunnel: it would terminate TLS, and its terms restrict video.

**Public entry (`vps01` → `edge01`)**

- Public: `join`, `auth`, `jellyfin` (15.3) and `requests` (both behind Authentik forward auth,
  `hl-media`), and `mc` (D-10). The bare domain `jollyhome.party` only redirects to `auth`
  (admin, 2026-12-08). `map` is public too, behind its existing Authentik forward auth
  (`hl-map-viewers`; admin, 2026-12-08). Tailscale-only: `admin`, `radarr`, `sonarr`, `prowlarr`,
  `torrent` (no public DNS record, no public route). `requests` was first kept off the internet
  (Seerr's login checks Jellyfin passwords, the local `Admin` included); the admin made it public on
  2026-12-08 once the Authentik gate existed, so only `hl-media` members reach that login.
- `vps01` runs a small TCP proxy (HAProxy) for 443: SNI passthrough, so TLS ends on `edge01` and
  the keys never leave the house; the **PROXY protocol** carries the visitor's real IP. Port 80
  only redirects to HTTPS.
- `edge01` gets a separate Traefik entrypoint for public traffic. It accepts the PROXY protocol
  only from `vps01` and has routes only for the public names, so an admin route cannot be reached
  from the internet even with a forged Host header.
- Tailscale grant: `tag:vps → tag:edge:<public port>` in addition to `tag:game:25565`; nothing else.

**Jellyfin goes public behind Authentik** (admin, 2026-12-08; replaces the earlier plan of a
public Jellyfin login protected by a brute-force block):

- The public Jellyfin router (entrypoint `public` only) gets Authentik forward auth, like the
  admin app and the map: its own proxy provider in `forward_single` mode, only `hl-media`. A
  visitor sees the Authentik login first (password only, no TOTP: admin, 2026-12-08), and Jellyfin's own
  login only after that. Without an Authentik account nobody reaches Jellyfin from the internet.
- The `websecure` router (home, Tailscale) stays as it is, so the Jellyfin apps on TVs and phones
  keep working there.
- Accepted limits: from outside only the **web browser** works. The Jellyfin apps and casting
  (Chromecast) cannot pass a login page; outside the house they need Tailscale. Browser users log in
  twice (Authentik, then Jellyfin). Since 2026-12-08 the SSO-Auth plugin (OIDC against Authentik,
  D-13) lets them sign in to Jellyfin with their Authentik session instead of a second password.
- Found after going public (2026-12-08): this also applies **at home**. Home devices ask the home
  router, which now returns the public record, so they take the public path through Authentik too.
  The apps work only with Tailscale on (Split DNS → `edge01`, no Authentik) or with the device's DNS
  set to the laptop's home address (`local` view; only while the laptop is at home, and that device
  loses DNS when it is not). A device that can run neither (the admin's TV) uses the browser or
  goes without Jellyfin; accepted by the admin. Not chosen: letting app requests or the home public
  IP skip Authentik (anyone could fake the header; the laptop travels, so "home IP" would mean any
  network it is on).
- Planned before going public (Jellyfin went public first, by admin decision; both done 2026-12-08):
  - R-40: the local `Admin` is not used for watching; every person uses their own LDAP account.
  - R-30: offboarding disables the Authentik user (this ends public access at once) and also ends
    existing Jellyfin sessions on home devices (procedure + check).
- The rate limit on the public entrypoint stays. A separate brute-force block (CrowdSec or
  fail2ban) is no longer a precondition: the only public login is Authentik's.

**Torrent exit (`media01` → `vps01`)**

- qBittorrent runs inside a **gluetun** container with a plain WireGuard tunnel to `vps01`;
  gluetun's kill switch means no tunnel = no traffic, never a fallback to the home IP.
- `vps01` gets its own WireGuard interface (UDP 51820 in the OCI security list) and its own nft
  table: SNAT out of the public IP for the tunnel only, one forwarded peer port back in. This is
  not a Tailscale exit node: only qBittorrent uses it, and the tailnet keeps its "no exit node"
  rule.
- Rate limits (2026-12-08): download **5 MiB/s**, upload **2 MiB/s**, seeding ratio 1.0 or 24 h.

**Order**: (1) HTTPS on the new domain, internal only → (2) public entry for `join`, `auth`
→ (3) Jellyfin public after its fixes → (4) torrent exit. Each step has its own
tests and can be rolled back on its own.

## Consequences

- Phones and TVs get trusted HTTPS; passwords no longer cross the LAN in plain text (R-27).
- `vps01` becomes a single point of failure for everything public, but not for home or Tailscale
  use: at home and on the tailnet the names resolve straight to `edge01`.
- Copyright complaints about torrent traffic go to Oracle, which can close the account and take
  down public Minecraft and the public entry with it. Legal sources only (R-26, R-37); a paid VPN
  endpoint in gluetun is the fallback with the same design.
- Devices that stored `http://jellyfin.home.arpa` must be re-pointed to
  `https://jellyfin.jollyhome.party` (the redirect works in browsers, not in every app).
- The Cloudflare token can change any DNS record of the zone: it is a secret (rotate on leak,
  INC procedure) and it never enters Git.
