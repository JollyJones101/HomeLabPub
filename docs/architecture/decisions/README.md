# Decisions

ADRs: one file per decision, `ADR-NNNN-short-name.md` (context → decision → consequences).

| ADR | Title | Status |
|---|---|---|
| [0001](ADR-0001-personal-adaptation.md) | Adapt the assignment to personal use | accepted |
| [0002](ADR-0002-domain.md) | Internal domain `home.arpa`, real domain kept possible | accepted |
| [0003](ADR-0003-guest-zone.md) | No guest Wi-Fi; Guest zone is simulated | accepted |
| [0004](ADR-0004-oracle-vm.md) | Oracle VM as outside test node | accepted |
| [0005](ADR-0005-static-address-block.md) | Shrink DHCP pool to free a static block | superseded by 0006 |
| [0006](ADR-0006-portable-lab-network.md) | Portable lab: internal NAT network on the host | accepted |
| [0007](ADR-0007-storage-hdd-only.md) | All VM storage on the HDD; NVMe untouched | accepted |
| [0008](ADR-0008-public-domain-and-vps-gateway.md) | `jollyhome.party`: HTTPS, public entry and torrent exit through `vps01` | accepted (partly supersedes 0002) |

## Decided without a separate ADR

| ID | Question | Decision |
|---|---|---|
| D-01 | VM resources | Keep the assignment cap (5 vCPU / 15 GB / 75 GB) — see [resource-budget.md](../resource-budget.md) |
| D-03 | Internal DNS on `edge01` | CoreDNS 1.15.0 (host networking): `view` plugin for tailnet / lab / local answers, authoritative `file` zones (ADR-0006, chunk 05) |
| D-07 | Documentation language | English |
| D-08 | Minecraft image/version | `itzg/minecraft-server:2026.11.1-java25`, vanilla Minecraft `26.3` (latest release on 2026-12-05); upgrades are a deliberate change: bump both, back up the world first |
| D-09 | VM storage | HDD only, NVMe untouched (ADR-0007) |
| D-11 | Media storage | Separate 300 GB thin disk on `media01` (`scsi1`, `backup=0`), ext4 at `/srv/media`, group `media` (GID 2000), **read-write** (future download tooling); one filesystem for `library/`, `downloads/`, `uploads/` so moves are instant and hardlinks work. Grows with `qm resize` + `resize2fs` |
| D-12 | Identity provider | Authentik `2026.11.0` (vendor compose, no Redis) on `media01` (on `auth01` since chunk 14, D-16) with PostgreSQL `16.11-alpine`; own UID 25900 (R-22), no Docker socket (no managed outposts), groups + enrollment flow as a **blueprint** in Git; HTTP only behind Traefik (R-27) |
| D-13 | Jellyfin login | Authentik **LDAP outpost** (`ghcr.io/goauthentik/ldap:2026.11.0`, own container, UID 25902, internal `ldap` network) + official Jellyfin **LDAP Authentication** plugin `24.0.0.0` (stable repo, ABI 12.0, auto-update off). The SSO/OIDC plugin (9p4, latest 4.0.0.4) targets Jellyfin 10.11 / .NET 9 and does not load on 12.4. Bind/search mode `direct` (each login checked live), password-only bind flow (no MFA, R-29), search filter limited to `hl-media`, no LDAP admins. Revisit OIDC when a 12.x SSO build exists. **Update 2026-12-08:** browsers also sign in with **OIDC** through the **SSO-Auth** plugin (fork MaxRink/jellyfin-plugin-sso `6.4.0.0`, a Jellyfin 12 build; provider name `authentik`), against the Authentik provider `jellyfin-oidc` ([jellyfin-oidc.yaml](../../../auth01/authentik/blueprints/jellyfin-oidc.yaml), `hl-media` only, client secret only in Authentik and the plugin config on `media01`). LDAP stays for the TV and phone apps |
| D-14 | Forward auth (admin app, map) | Authentik **embedded outpost** (inside `authentik-server`, no extra container or socket), one proxy provider per app in `forward_single` mode, Traefik `forwardAuth` to `10.27.0.22:9000/outpost.goauthentik.io/auth/traefik` with `trustForwardHeader: false`, after a `strip-identity` middleware that removes client-supplied `X-authentik-*` headers. Admin app: `hl-admins` + TOTP step-up (authorization flow `hl-admin-authorization`, no device = denied), small nginx page instead of `traefik/whoami` (whoami echoes every header incl. cookies). Map: `hl-map-viewers` only |
| D-15 | World map renderer | **uNmINeD CLI `0.20.11-dev`** (linux-x64), the renderer that reads the Minecraft 26.x `dimensions/` layout; approved by the admin 2026-12-06. Closed source, free for non-commercial use, no redistribution: the binary lives in `/var/lib/homelab/unmined` on `game01`, never in Git (R-34). Runs once, by hand, in a throwaway `debian:13-slim` container (no network, UID 25084, read-only, 1 vCPU / 1 GB) on a snapshot taken with `save-off`/`save-all`; area `r((-2,-1),(0,0))` (the explored regions); no player data. Output (static web map) in `/var/lib/homelab/world-map`, served read-only by the map container |
| D-16 | Authentik on its own VM | `auth01` (VMID 120, `10.27.0.20`, 2 vCPU / 1.5 GB / 10 GB on the HDD) runs PostgreSQL, server, worker and the LDAP outpost; moved from `media01` in chunk 14 by `pg_dump` → restore, same `.env` values (secret key kept, so sessions and stored secrets survive). Reason: the identity provider should not share a VM with Jellyfin and torrent software (R-26). `media01` went from 5.5 to 4.5 GB to pay for it. LDAP outpost published on `10.27.0.20:3389` for `media01` only (R-36); no Tailscale on `auth01` yet: admin SSH via the `pve` jump host |
| D-17 | Request + download stack (the "JellyBridge" setup) | On `media01`, next to Jellyfin, so `downloads/` → `library/` are hardlinks on one filesystem (D-11). **JellyBridge `5.3.12.0`** (Jellyfin plugin, GPL-3.0, ABI 12.0; endpoints admin-only since v5.0) shows Seerr's discover lists as a Jellyfin library and turns a favourite into a request. **Seerr `v3.5.2`** (`requests.*`, own Jellyfin login → LDAP → `hl-media`), **Radarr `7.0.3`**, **Sonarr `4.0.20`**, **Prowlarr `3.1.0`**, **qBittorrent `5.3.1`** (LinuxServer images in non-root mode). Each runs as its own UID, group `media`; *arr/qBittorrent UIs only via forward auth (`hl-admins` + TOTP), their own login set to "External" (R-38). Torrents first left straight from the home IP (admin decision, R-37); since chunk 15.4 qBittorrent runs inside **gluetun** and leaves only through a WireGuard tunnel to `vps01`, which SNATs it to its public IP: peers never see the home IP, and no tunnel = no traffic (ADR-0008). Indexers: chosen by the admin, legal content only (R-26) |
| D-10 | Public Minecraft via `vps01` | **nftables DNAT + masquerade on `vps01`** in its own table `inet mcfwd` ([oracle/mc-forward](../../../oracle/mc-forward/)): players connect to the Oracle public IP on TCP 25565, `vps01` forwards over Tailscale to `game01:25565`. Policy grant `tag:vps → tag:game:25565`, nothing else. Rejected: HAProxy/nginx stream (an extra daemon for the same result; vanilla can't read the PROXY protocol either) and Velocity (keeps player IPs, but needs a proxy-forwarding setup on the server). Cost: `game01` sees every public player as `vps01`, so IP bans on the server are useless; `online-mode` + the enforced whitelist are the real gate, plus per-IP connection limits on `vps01` (R-39) |

## Open decisions

| ID | Question | Options | Leaning | Needed by |
|---|---|---|---|---|
| D-04 | Tailscale control plane | Tailscale SaaS vs. Headscale | Tailscale SaaS (assignment requirement) | chunk 4 |
