# Change & problem log

Operational changes and problems as they happen (the process log tells the story; this is the
short ledger). The single multi-layer incident gets its own `incident-report.md` in chunk 13.

| Date | Host | Type | What changed / what broke | Ref (commit / issue / test) |
|---|---|---|---|---|
| 2026-12-05 | — | change | Repo skeleton and design docs created | chunk 00 |
| 2026-12-05 | — | change | Inventory recorded; ADR-0002..0004; vps01 guide | chunk 00 |
| 2026-12-05 | — | design | Portable NAT network (ADR-0006), ADR-0005 superseded | chunk 00 |
| 2026-12-05 | pve | change | rpcbind disabled; Tailscale installed (`tag:pve`) | chunk 01B |
| 2026-12-05 | pve | problem | `tailscale up` tag refused: missing `tagOwners` → added to policy | chunk 01B |
| 2026-12-05 | pve | change | vmbr0 → DHCP, vmbr1 10.27.0.1/24, hosts → 10.27.0.1, ip_forward on | chunk 01B |
| 2026-12-05 | pve | change | nftables `inet homelab` + `pve-profile` installed, nftables enabled | chunk 01B |
| 2026-12-05 | pve | test | Reboot: boots in `away`, Tailscale ok, LAN blocked until `home` | chunk 01B |
| 2026-12-05 | repo | change | `.gitattributes`: LF everywhere (CRLF breaks scripts on Linux) | — |
| 2026-12-05 | pve | change | Debian 13 cloud image verified; template 9000 created | chunk 02 |
| 2026-12-05 | pve | problem | Template SSH key had CRLF (`%0D%0A`) → stripped and re-set | chunk 02 |
| 2026-12-05 | pve | change | VMs 121 edge01, 122 media01, 123 game01 cloned and started | chunk 02 |
| 2026-12-05 | all VMs | test | NAT internet, DNS, NTP, SSH policy, listeners checked; PVE-01, MGT-01 PASS | chunk 02 |
| 2026-12-05 | all VMs | change | Baseline: guest agent, unattended-upgrades, tz, LLMNR off, SSH `AllowGroups sshadmins` + no root, `inet vmfw` firewall | chunk 03 |
| 2026-12-05 | all VMs | change | Docker CE 29.10.1 + Compose v5.8.1 from Docker apt repo, log rotation | chunk 03 |
| 2026-12-05 | all VMs | test | SSH negative tests, lateral SSH blocked, hello-world, reboot persistence: PASS | chunk 03 |
| 2026-12-05 | repo | change | Per-VM `compose.yml` + `.env.example` skeletons | chunk 03 |
| 2026-12-05 | tailnet | change | `tagOwners` for pve/edge/media/game/vps added | chunk 04 |
| 2026-12-05 | VMs | change | Tailscale 1.106.4 installed; edge01/media01/game01 joined with tags, `--accept-dns=false` | chunk 04 |
| 2026-12-05 | tailnet | change | Strict policy from `tailscale/policy.hujson` applied (built-in tests pass) | chunk 04 |
| 2026-12-05 | tailnet | test | Reachability before/after; personal devices still reachable via `autogroup:self` | chunk 04 |
| 2026-12-05 | tailnet | decision | Old Oracle instance left as is until reinstall as `vps01`/`tag:vps`; risk R-21 logged | chunk 04 |
| 2026-12-05 | edge01 | change | CoreDNS 1.15.0 (host net) with tailnet/lab/local views; `services.d/10-dns.nft` opens 53 | chunk 05 |
| 2026-12-05 | all VMs | change | systemd-resolved: `~home.arpa` → `10.27.0.21` (`20-home-arpa.conf`) | chunk 05 |
| 2026-12-05 | edge01 | problem | Unknown names → SERVFAIL (`hosts` plugin has no SOA) → switched to `file` zones, NXDOMAIN | chunk 05 |
| 2026-12-05 | PC/VMs | test | Tailnet, lab and local views + NXDOMAIN + forwarding: PASS (Split DNS pending) | DNS-01 |
| 2026-12-05 | tailnet | change | Split DNS `home.arpa` → `<ts-edge01>` (console); DNS-01 PASS | chunk 05 |
| 2026-12-05 | game01 | change | Minecraft 26.3 (`itzg/minecraft-server:2026.11.1-java25`, host net), `services.d/20-minecraft.nft` | chunk 06 |
| 2026-12-05 | game01 | change | Container UID 1000 → 25565 (1000 = `labadmin`), heap 2G → 1792M (OOM headroom) | chunk 06 |
| 2026-12-05 | game01 | test | LAN ping OK, RCON closed, non-group tailnet denied, world survives down/up | MC-02, VPN-03 (partial) |
| 2026-12-05 | tailnet | test | Path analysis: PC → all lab nodes direct over LAN (1 ms); lab nodes cannot see each other (netmap) | chunk 07 |
| 2026-12-05 | edge01 | change | Traefik v3.8.0 (host net, file provider, no dashboard, path-less access log), `20-web.nft` | chunk 08 |
| 2026-12-05 | edge01 | change | `aliasHeadersStrategy: delete` after Traefik startup warning (header spoofing) | chunk 08 |
| 2026-12-05 | media01 | change | Join page (nginx-unprivileged, UID 25080) on `10.27.0.22:8080`; `backend_guard` forward chain | chunk 08 |
| 2026-12-05 | PC/VMs | test | Join page LAN + tailnet, headers, 404s, backend only from edge01 (also after reboot) | WEB-01, WEB-02 |
| 2026-12-05 | tailnet/game01 | test | Admin in `group:minecraft` + whitelisted: joined over Tailscale (source <ts-pc>) | MC-01, VPN-02 |
| 2026-12-06 | pve | test | Lid-close test by admin: host keeps running | chunk 01 |
| 2026-12-06 | pve | decision | No DHCP reservation for the laptop; risk R-24 accepted | chunk 05 |
| 2026-12-06 | pve | change | Host had rebooted (boots in `away` by design) → `pve-profile home`; LAN access restored | chunk 01 |
| 2026-12-06 | oracle | change | Old instance replaced by a fresh Ubuntu 24.04.5 (aarch64), to become `vps01` | chunk 04 |
| 2026-12-06 | tailnet | change | Old Oracle node removed; `vps01` (Ubuntu 24.04.5) joined as `tag:vps`, `--accept-dns=false` | chunk 04 |
| 2026-12-06 | vps01 | change | SSH: no root, `AllowUsers ubuntu`; rpcbind disabled; full upgrade | chunk 04 |
| 2026-12-06 | vps01 | test | Outside probes to 8 lab ports: all blocked; lab nodes not visible | SEC-01 (outside) |
| 2026-12-06 | media01 | change | 300 GB data disk (`scsi1`, thin, `backup=0`) → `/srv/media`, group `media` 2000; reboot test ok | D-11 |
| 2026-12-06 | media01 | change | Jellyfin 12.4.0 (UID 25096:2000, 1.5 CPU / 2 GiB, `10.27.0.22:8096`), `network.xml` KnownProxies=edge01 | chunk 09 |
| 2026-12-06 | edge01 | change | Route `jellyfin.home.arpa` with temporary `setup-admin-only` allow-list (wizard protection) | chunk 09 |
| 2026-12-06 | all | test | 8096 only reachable from edge01; LAN 403 during setup | PRX-02 |
| 2026-12-06 | media01 | change | Admin finished the Jellyfin wizard (first attempt stopped before "Finish": still `false`, route kept closed) | chunk 09 |
| 2026-12-06 | edge01 | change | `setup-admin-only` removed from the Jellyfin route; LAN + tailnet 200, `/Startup/User` and `/Users` 401 | chunk 09 |
| 2026-12-06 | media01 | change | Authentik 2026.11.0 (server + worker, UID 25900) + PostgreSQL 16.11 (UID 70), networks `apps`/`authentik`/`authentik-db` (internal), only `10.27.0.22:9000` published | chunk 10, D-12 |
| 2026-12-06 | media01 | change | Blueprint `homelab.yaml`: groups `hl-*`, flow `hl-enrollment` (invitation only → `hl-pending`), password policy | chunk 10 |
| 2026-12-06 | edge01 | change | Route `auth.home.arpa` with temporary `setup-admin-only` (initial-setup protection) | chunk 10 |
| 2026-12-06 | media01 | change | Test identities `t-guest` (via invitation), `t-player`, `t-family`, `t-mapper`, `t-admin`; no passwords left | chunk 10 |
| 2026-12-06 | media01 | change | Join page: step 3 "Create your HomeLab account", link to the flow without a token | chunk 10 |
| 2026-12-06 | all | test | IAM-03, IAM-04, IAM-05 (IdP level), PRX-03 DB part | chunk 10 |
| 2026-12-06 | media01 | change | Admin finished Authentik initial setup: `akadmin` has a password + confirmed TOTP, only superuser; `initial-setup` flow now "does not apply" | chunk 10 |
| 2026-12-06 | edge01 | change | `setup-admin-only` removed from the auth route; LAN + tailnet 200, admin APIs 403 without login, 9000 direct still closed | chunk 10 |
| 2026-12-06 | media01 | change | Blueprint `jellyfin-ldap.yaml`: bind flow `hl-ldap-bind` (password only), LDAP provider `jellyfin-ldap` (direct), application `jellyfin` → `hl-media`, outpost `ldap-jellyfin` | chunk 11, D-13 |
| 2026-12-06 | media01 | change | Container `ak-ldap` (LDAP outpost 2026.11.0, UID 25902, read-only) on new internal network `ldap`; Jellyfin joins `ldap`; `AK_LDAP_TOKEN` in `.env` | chunk 11 |
| 2026-12-06 | media01 | change | Service account `svc-jellyfin-ldap` (app password, search on this provider only via role `jellyfin-ldap-search`) | chunk 11, R-31 |
| 2026-12-06 | media01 | change | Admin installed Jellyfin LDAP Authentication plugin 24.0.0.0; config written with Jellyfin stopped, auto-update off | chunk 11 |
| 2026-12-06 | all | test | JEL-02, VPN-04, IAM-05 (Jellyfin), JEL-01 login, IAM-06 / FAIL-01 Jellyfin parts; existing session survives deactivation (R-30) | chunk 11 |
| 2026-12-06 | media01 | change | Join page: Jellyfin card says how to sign in | chunk 11 |
| 2026-12-06 | media01 | change | Blueprint `forward-auth.yaml`: TOTP step-up flow `hl-admin-authorization`, proxy providers `admin-forward-auth` / `map-forward-auth` (forward_single), apps `hl-admin` → `hl-admins`, `hl-map` → `hl-map-viewers`, bound to the embedded outpost | chunk 12, D-14 |
| 2026-12-06 | media01 | change | Admin app (nginx 1.31.7, UID 25081) on `10.27.0.22:8081` | chunk 12 |
| 2026-12-06 | game01 | change | Map web container (nginx 1.31.7, UID 25082, 64 MiB) on `10.27.0.23:8080` with a placeholder page; `services.d/30-backend-guard.nft` | chunk 12 |
| 2026-12-06 | edge01 | change | Middlewares `strip-identity` + `authentik` (forwardAuth); routes `admin.*` and `map.*` with outpost path routers (priority 200) | chunk 12 |
| 2026-12-06 | all | test | IAM-01, IAM-02, MAP-02, MAP-03, SEC-02, PRX-01, PRX-03, FAIL-01 parts; MAP-01 route only (no render yet) | chunk 12 |
| 2026-12-06 | media01 | change | Admin moved Authentik admin rights to a personal account (superuser, TOTP, `hl-admins` + `hl-map-viewers` + `hl-media`) and deactivated `akadmin`; recovery via `ak create_recovery_key` (runbook 10.4) | chunk 12 |
| 2026-12-06 | game01 | change | uNmINeD CLI 0.20.11-dev (linux-x64, SHA-256 `2e557e28bc507acc0c0327f676f243f18133dc05e5840ba3fd9317ffb76234b2`) in `/var/lib/homelab/unmined`, approved by the admin | chunk 12, D-15 |
| 2026-12-06 | game01 | change | First map render (regions `r((-2,-1),(0,0))`, 1.7 MB) published to `/var/lib/homelab/world-map`; map container now serves that folder | chunk 12 |
| 2026-12-06 | all | test | MAP-01 with the rendered map | chunk 12 |
| 2026-12-06 | pve | change | `pve-profile`: `home` no longer opens SSH/UI on `vmbr0`; new break-glass `home-mgmt`; status shows it (INC-02, admin decision) | chunk 13, R-35 |
| 2026-12-06 | media01, game01 | change | `30-backend-guard.nft`: reject (TCP reset) from `edge01` to published backend ports when the container is down, instead of a silent drop (INC-01) | chunk 13 |
| 2026-12-06 | all | test | FAIL-01 formal run, SEC-01 inside (FAIL → fixed → PASS), PVE-01 all services, PRX-01 both entrypoints, VPN-01 over Tailscale | chunk 13 |
| 2026-12-06 | repo | check | History scan: no secrets, keys, `.env`, media, worlds, public IPs or personal data in content | chunk 13 |
| 2026-12-06 | repo | docs | New `docs/access/reverse-proxy.md` and `identity-access-matrix.md` (assignment §9 layout) | chunk 13 |
| 2026-12-06 | pve | change | New VM `auth01` (VMID 120, `10.27.0.20`, 2 vCPU / 1.5 GB / 10 GB); `media01` 5.5 → 4.5 GB | chunk 14, D-16 |
| 2026-12-06 | auth01, media01, edge01 | change | Authentik + LDAP outpost moved from `media01` to `auth01` (DB dump/restore, same secrets); Traefik and Jellyfin LDAP repointed; `backend_guard` per port on `auth01` | chunk 14, D-16, R-36 |
| 2026-12-06 | media01 | change | Seerr v3.5.2, Radarr 7.0.3, Sonarr 4.0.20, Prowlarr 3.1.0, qBittorrent 5.3.1 (LinuxServer non-root); JellyBridge 5.3.12.0 plugin (MD5 3F12FB3DBC52CAD427EE0743BCCB3563) | chunk 14, D-17 |
| 2026-12-06 | auth01, edge01 | change | Forward auth for `radarr/sonarr/prowlarr/torrent.*` (`hl-admins` + TOTP); `requests.*` route; DNS records in all views | chunk 14 |
| 2026-12-06 | repo | fix | `vm-baseline.sh` starts `nftables` (was enable only) | chunk 14 |
| 2026-12-07 | auth01 | change | Seerr tile "Requests (Seerr)" in Authentik (bookmark app, no provider), bound to `hl-media` | chunk 14, D-17 |
| 2026-12-07 | media01 | fix | `UMASK: "002"` for qBittorrent/Radarr/Sonarr (hardlinks under `protected_hardlinks`); memory Radarr/Sonarr 384 → 512 MiB, Prowlarr 256 → 384 MiB after an OOM kill | chunk 14, DL-04 |
| 2026-12-07 | vps01 | change | Public Minecraft forward: nft table `inet mcfwd` (DNAT 25565 → `game01` over Tailscale, masquerade, per-IP limits), `mc-forward.service`, `ip_forward = 1` | D-10, R-39 |
| 2026-12-07 | tailnet | change | Policy: grant `tag:vps → tag:game:25565`; the `tag:vps` policy test now accepts 25565 and still denies the rest (admin pastes it into the console) | D-10 |
| 2026-12-07 | tailnet | problem | After pasting the D-10 policy from Git, Minecraft over Tailscale stopped working (public path fine): the Git copy has `group:minecraft: []`, so pasting wiped the members kept only in the console. Fix: admin re-adds them; warning added in `policy.hujson` | D-10 |
| 2026-12-07 | media01, repo | docs | Join page: Minecraft card says to ask the admin for the public address (no IP on the page); README, overview, closing answer, identity matrix, IP plan, ADR-0004 updated for the public Minecraft path | D-10 |
| 2026-12-08 | all | test | Admin's demo checks verified against the lab logs: phone off-LAN → DERP (2026-12-07); `vps01` ↔ `game01` direct at times, DERP(ams) 30 ms now; break-glass Jellyfin `Admin` ✅; JEL-01 playback only as the local `Admin` (stays 🟨); VPN-03, MC-02 and the MC friend/refusal left no trace (stay 🟨) | chunks 06/07/11/13 |
| 2026-12-08 | media01 | problem | Local Jellyfin `Admin` used as the everyday account on the browser, phone and TV → new risk R-40 | R-40 |
| 2026-12-08 | repo | decision | ADR-0008: `jollyhome.party` (Cloudflare), HTTPS, public entry + torrent exit via `vps01`; roadmap chunk 15 | ADR-0008 |
| 2026-12-08 | media01 | change | qBittorrent global download limit 0 (unlimited) → 5 MiB/s (`dl_limit` 5242880, by API); upload stays 2 MiB/s | ADR-0008, 15.4 |
| 2026-12-08 | edge01 | change | CoreDNS serves `jollyhome.party` next to `home.arpa` from the same zone files (no `$ORIGIN`, serial 2026120801); backup `/var/tmp/dns.bak-20261208` | 15.1 |
| 2026-12-08 | edge01, pve | change | Port 443 open on `edge01` (`20-web.nft`) and forwarded in `pve-profile home`; backup `/root/pve-profile.bak-20261208` | 15.1 |
| 2026-12-08 | repo | change | Prepared, not deployed: Traefik `websecure` + Let's Encrypt DNS-01, routes on 443, HTTP redirects; Authentik providers, Jellyfin URL and join page on `https://*.jollyhome.party` (waits for the Cloudflare token) | 15.1 |
| 2026-12-08 | media01 | problem | qBittorrent `unhealthy` since the reboot: its healthcheck calls the API from inside the container without logging in (`bypass_local_auth` off) and gets 403; the app itself works. Not fixed yet | — |
| 2026-12-08 | edge01 | change | Switch to HTTPS: Traefik `websecure` + `le` resolver live, `DOMAIN=jollyhome.party`; wildcard certificate issued in 25 s (valid to 2027-03-08); port 80 only redirects. Backup `/var/tmp/edge01-pre15.tar` | 15.1, R-27 |
| 2026-12-08 | auth01 | change | Blueprints `forward-auth` + `jellyfin-ldap` re-applied on the new names; embedded outpost `authentik_host` → `https://auth.jollyhome.party/` (by `ak shell`, not in a blueprint). Backup `/var/tmp/blueprints-pre15.tar` | 15.1 |
| 2026-12-08 | media01 | change | `DOMAIN=jollyhome.party`, Jellyfin `PublishedServerUrl` on HTTPS (container recreated), join page links; qBittorrent host list + `torrent.jollyhome.party`. Backup `/var/tmp/media01-pre15.tar` | 15.1 |
| 2026-12-08 | edge01 | change | Traefik `public` entrypoint `:8443` (PROXY protocol trusted only from `vps01`, rate limit 20/s burst 100); `join`, `auth`, `requests` attached; Authentik `/if/admin` 403 publicly; nft: 8443 only from `vps01` on `tailscale0`. Backup `/var/tmp/edge01-pre152.tar` | 15.2 |
| 2026-12-08 | vps01 | change | HAProxy 2.8: 443 SNI allow-list passthrough → `edge01:8443` with PROXY v2, per-IP connection limits; 80 → HTTPS redirect; iptables 80/443 (backup `rules.v4.bak-20261208`); admin opened OCI TCP 80/443 | 15.2 |
| 2026-12-08 | tailnet | change | Policy: grant `tag:vps → tag:edge:8443`; tests accept it and deny `edge01` 80/443/53/22 (admin pasted it) | 15.2 |
| 2026-12-08 | edge01, vps01 | change | `requests` taken off the public entry (router back to `websecure` only, removed from `public-hosts.lst`): Seerr's login checks Jellyfin passwords, `Admin` included (admin decision) | 15.2, R-40 |
| 2026-12-08 | cloudflare | change | DNS-only A records `join`, `auth`, `mc` → `vps01` (TTL 300, by API with the zone token); zone was empty before. Public resolvers: these three resolve, every other name NXDOMAIN | 15.2 |
| 2026-12-08 | media01 | docs | Join page: `mc.jollyhome.party` works at home, over Tailscale and from outside (split horizon) | 15.2 |
| 2026-12-08 | cloudflare | problem | `mc.jollyhome.party` unreachable from outside right after the record was created; worked about 20 min later without changes. Cause: negative DNS caching (NXDOMAIN cached up to 1800 s, the zone's SOA minimum). Lesson: create public records before anyone looks the name up, or wait 30 min before testing | 15.2 |
| 2026-12-08 | vps01 | change | WireGuard `wg0` (10.99.0.1, UDP 51820, one peer `media01`); `mcfwd` table extended: tunnel → internet only (private ranges, VCN, metadata, tailnet blocked), SNAT, TCP/UDP 51413 → 10.99.0.2; iptables INPUT 51820 + FORWARD `wg0`↔`enp0s6`. Backups `/etc/mc-forward.nft.bak-20261208`, `rules.v4.bak-154`; admin opened OCI UDP 51820 + TCP/UDP 51413 | 15.4 |
| 2026-12-08 | media01 | change | gluetun v3.41.3 (custom WireGuard to `vps01`, kill switch); qBittorrent `network_mode: service:gluetun`, web UI published on gluetun, alias `qbittorrent`; listening port 51413, UPnP off. Backups `/var/tmp/compose.pre154.yml`, `/var/tmp/qbittorrent-pre154.tar` | 15.4, R-37 |
| 2026-12-08 | media01, vps01 | test | Exit IP = Oracle IP; tunnel stopped → 0 packets outside the tunnel, web UI still up; peer port open from outside; Radarr/Sonarr reach `qbittorrent:8090`; Minecraft and public web unaffected | DL-06 |
| 2026-12-08 | media01 | change | Radarr: `Remux-1080p` removed from the HD-1080p and HD 720p/1080p profiles (it grabbed a 43 GB remux); Radarr + Sonarr: 1080p qualities preferred 35, max 70 MB/min (bulk `qualitydefinition/update` was silently ignored, per-item PUT works). Backups `/var/tmp/{radarr,sonarr}-quality-pre-size.json` | DL-04 |
| 2026-12-08 | repo | design | 15.3 changed (admin): public Jellyfin behind Authentik forward auth (`hl-media`) on the `public` entrypoint only; home/Tailscale unchanged so apps keep working; brute-force block no longer a precondition. ADR-0008 updated | 15.3, R-29 |
| 2026-12-08 | auth01 | change | Blueprint `forward-auth`: provider `jellyfin-forward-auth` + hidden application `hl-jellyfin-web` (`hl-media`), on the embedded outpost. Backup `/var/tmp/forward-auth.pre153.yaml` | 15.3 |
| 2026-12-08 | edge01 | change | Traefik: `jellyfin-public` + `jellyfin-public-outpost` on the `public` entrypoint only, with forward auth; `websecure` router unchanged (tested first in a throwaway Traefik). Not public yet: no HAProxy entry, no DNS record (waits for R-40). Backup `/var/tmp/jellyfin.yml.pre153` | 15.3 |
| 2026-12-08 | repo | docs | Offboarding: also delete the user's Authentik sessions (ends public Jellyfin access at once) | R-30 |
| 2026-12-08 | repo | decision | Public Jellyfin login: Authentik password only, no TOTP (admin) | 15.3, R-29 |
| 2026-12-08 | vps01, cloudflare | change | Jellyfin public: `jellyfin.jollyhome.party` in HAProxy `public-hosts.lst` (backup `/var/tmp/public-hosts.lst.pre153`) + DNS-only A record (TTL 300). Before R-40, by admin decision; every public request first meets the Authentik gate | 15.3, R-40 |
| 2026-12-08 | repo | docs | Jellyfin apps on home Wi-Fi without Tailscale hit the Authentik gate (home router returns the public record); documented as an accepted limit, fix per device = Tailscale | 15.3 |
| 2026-12-08 | repo | docs | Approval routine: players get `hl-players` + `hl-map-viewers` (players may see the map); both groups kept, as the assignment requires (line 511, MAP-01/02) | IAM-04 |
| 2026-12-08 | all | test | Network/security sweep after chunk 15: exposure and segmentation as designed; findings: vps01 SSH open to the internet (key-only), no HSTS header, unlisted tailnet node | SEC-01, SEC-02 |
| 2026-12-08 | auth01, edge01, vps01, cloudflare | change | Seerr (`requests`) public behind Authentik forward auth (`hl-media`), same pattern as Jellyfin: provider + hidden app, `requests-public*` routers on `public` (tested in a throwaway Traefik), HAProxy list, DNS-only record. Reverses the earlier "Tailscale-only" decision now that the gate exists (admin). Backups `/var/tmp/forward-auth.pre-seerr.yaml`, `/var/tmp/requests.yml.pre-public`, `/var/tmp/public-hosts.lst.pre-seerr` | 15.3, R-40 |
| 2026-12-08 | media01 | change | R-40 done: all devices off the local Jellyfin `Admin`, onto personal LDAP accounts; real `hl-media` login from 4G to Jellyfin and Seerr works (admin report) | 15.3, R-40 |
| 2026-12-08 | repo | docs | Access docs brought up to chunk 15: identity-access matrix (internet column for Jellyfin/Seerr, HAProxy and Seerr layers, new secrets), identity lifecycle (new domain, Seerr offboarding step, R-40, `t-*` users deleted), reverse proxy (entrypoints `websecure`/`public`, public routes), zones matrix rows 25–31 (public entry, torrent exit), Tailscale policy (`tag:vps → tag:edge:8443`, Split DNS), README, overview | 15 |
| 2026-12-08 | edge01, vps01, cloudflare | change | Bare domain `jollyhome.party` redirects to `https://auth.jollyhome.party/`: Traefik `apex.yml` (`websecure` + `public`), apex A record in the three CoreDNS zones (serial 2026120802), `public-hosts.lst` on `vps01`, DNS-only A record at Cloudflare. Backups: `edge01:/var/tmp/pre-apex/`, `vps01:/var/tmp/public-hosts.lst.pre-apex` (admin request) | 15 |
| 2026-12-08 | edge01, vps01, cloudflare | change | World map public: `map` routers also on the `public` entrypoint (same Authentik forward auth, `hl-map-viewers`; tested in a throwaway Traefik and from `vps01` first), `map.jollyhome.party` in `public-hosts.lst`, DNS-only record at Cloudflare. Internet: every path 302 to Authentik, backend never reached. Backups: `edge01:/var/tmp/map.yml.pre-public`, `vps01:/var/tmp/public-hosts.lst.pre-map` (admin request) | 15 |
| 2026-12-08 | auth01, media01 | change | Jellyfin browser single sign-on: blueprint `jellyfin-oidc.yaml` (provider `jellyfin-oidc`, client ID `jellyfin`, strict redirect URI, hidden app `hl-jellyfin-sso` → `hl-media`) + plugin SSO-Auth `6.4.0.0` (Jellyfin 12 build) with provider `authentik`; client secret only in Authentik and the plugin config. LDAP stays for the apps | D-13, runbook 11.5 |
