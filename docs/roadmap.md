# Roadmap — build chunks

Each chunk is small, builds only on earlier chunks, and ends with a **done-check**: the tests that
must pass before moving on. When a chunk is finished: update the docs, add a
[process log](process/process-log.md) entry, commit, and tag `chunk-NN`.

Status legend: ⬜ not started · 🟨 in progress · ✅ done

| # | Chunk | Assignment week | Status |
|---|---|---|---|
| 00 | Foundations & inventory | 1 | ✅ |
| 01 | Proxmox host baseline | 1–2 | ✅ |
| 02 | Debian template + three VMs | 2 | ✅ |
| 03 | VM hardening + Docker baseline | 3–4 | ✅ |
| 04 | Tailscale nodes, tags and policy | 5 | ✅ (backup admin open) |
| 05 | Internal DNS + Split DNS | 6 | ✅ |
| 06 | Minecraft on `game01` | 6–7 | ✅ (friend join + non-whitelisted refusal open: only the admin's account has reached the server) |
| 07 | VPN path analysis | 7 | ✅ (phone off-LAN 2026-12-07: DERP; `vps01` ↔ `game01`: direct or DERP, §7.2) |
| 08 | Traefik + join page + backend isolation | 8 | ✅ |
| 09 | Jellyfin behind Traefik | 8 | ✅ |
| 10 | Authentik, groups, invite enrollment | 9 | ✅ |
| 11 | Jellyfin login via Authentik (LDAP) + lifecycle | 9 | 🟨 (playback as an LDAP user open: every play so far was the local `Admin`; R-30, R-40) |
| 12 | Forward auth: admin app (TOTP) + world map | 10 | ✅ (SEC-01 inside variant moves to 13) |
| 13 | Failure tests, incident report, full matrix | 11 | 🟨 (admin demo checks open) |
| 14 | Media requests: Authentik to `auth01`, JellyBridge + Seerr + download stack (D-16, D-17) | admin request 2026-12-06 | 🟨 (admin: Seerr setup, JellyBridge config, indexers) |
| 15 | `jollyhome.party`: HTTPS, public entry + torrent exit via `vps01` (ADR-0008) | admin request 2026-12-08 | 🟨 (15.1 HTTPS live; 15.2 public entry + DNS live (4G check by admin); 15.3 Jellyfin + Seerr public behind Authentik, R-40 done, 4G login confirmed by admin; 15.4 torrent exit live) |
| 14+ | Extensions (monitoring, backups) | after all tests pass | ⬜ |

---

## 00 — Foundations & inventory

**Goal:** know exactly what you have before building.

- [x] Laptop CPU + RAM (i7-10750H 6c/12t, 16 GiB) → [resource-budget.md](architecture/resource-budget.md)
- [x] Laptop disk: 1 TB HDD
- [x] Ethernet: yes, host currently `192.168.0.231`
- [x] Home LAN `192.168.0.0/24`, gateway `.1`, DHCP `.2–.254` → [ip-plan.md](network/ip-plan.md)
- [x] Portability requirement → internal NAT network `10.27.0.0/24` (ADR-0006; ADR-0005 superseded)
- [x] Optional: DHCP reservation for the laptop in the home router — decided: not used (risk R-24)
- [x] Guest Wi-Fi: not used, Guest zone simulated (ADR-0003)
- [x] Oracle VM: ARM, plan decided (ADR-0004); set up per [oracle/vps01.md](../oracle/vps01.md) steps 1–3
- [x] Decide D-01, D-02, D-07
- [x] Tailscale account exists (no nodes added yet)
- [ ] GitHub issues or a project board for tasks, risks, bugs

**Done-check:** every placeholder in resource-budget and ip-plan filled in; `PVE-01` plan written.

## 01 — Proxmox host baseline

**Goal:** a stable, updated host that runs *no* workloads itself.

- [x] `vmbr0` (Ethernet) to DHCP; `vmbr1` internal `10.27.0.1/24`, no port; hostname → `10.27.0.1` in `/etc/hosts`
- [x] IP forwarding + nftables on the host: masquerade `10.27.0.0/24` out, forward policy drop except VM outbound
- [x] Location profiles `home` (DNAT 80/53 → edge01, 25565 → game01) and `away` (no DNAT), files in `proxmox/`, switch script in `scripts/`
- [x] Tailscale on the host as `tag:pve` (UI/SSH reachable away from home; admins only, policy in chunk 04)
- [x] No-subscription repo, disable enterprise repo, full upgrade
- [x] Laptop specifics: ignore lid close (`HandleLidSwitch=ignore`), disable sleep — lid test passed (2026-12-06)
- [x] SSH key-only for root; management only via LAN (`home`) or Tailscale
- [x] Record host listeners (`ss -tulpn`); `rpcbind` disabled

**Done-check:** host reboots cleanly, survives lid close, UI + SSH work from the Windows PC;
a test VM on `vmbr1` reaches the internet; after a move (or swap to a phone hotspot) the host
gets a new outer IP and the UI is still reachable over Tailscale.

## 02 — Debian template + three VMs

**Goal:** reproducible VMs.

- [x] Debian 13 cloud image → template 9000 (cloud-init: `labadmin`, SSH key, no password login)
- [x] Clone `edge01` 121 (1c/1.5G/10G), `media01` 122 (2c/5.5G/28G), `game01` 123 (2c/3.5G/12G), one VirtIO NIC on `vmbr1`
- [x] Static IPs `10.27.0.21–.23`, gateway `10.27.0.1`, DNS `9.9.9.9 1.1.1.1`, hostnames, NTP synced
- [x] First check: VMs reach the internet through the host NAT (ping + HTTPS)
- [x] Packages upgraded on first boot (cloud-init `ciupgrade`); `unattended-upgrades` moves to chunk 03
- [x] Listener inventory **before** installing anything → [vm-inventory.md](../proxmox/vm-inventory.md)

**Done-check:** `MGT-01` (admin SSH with a key works), `PVE-01` (budget respected).

## 03 — VM hardening + Docker baseline

**Goal:** a safe base on every VM to deploy Compose stacks on.

- [x] Base packages: `qemu-guest-agent`, `unattended-upgrades`; timezone; disable LLMNR (`systemd-resolved` port 5355 on all interfaces)
- [x] SSH: key only, no root login (`PermitRootLogin no`), `AllowGroups sshadmins`
- [x] nftables baseline per VM (`inet vmfw`): default drop inbound, SSH only from the jump host and `tailscale0`
- [x] Docker Engine 29.10.1 + Compose v5.8.1 from Docker's apt repo (documented in the runbook)
- [x] Understand and document `DOCKER-USER`: published ports skip `INPUT`, so backend restrictions go there (R-20)
- [x] Repo skeleton: `edge01/`, `media01/`, `game01/` with `compose.yml` + `.env.example`
- [x] Listener inventory **after**

**Done-check:** `docker compose version` on all VMs; `SEC-02` first version (non-admin cannot SSH).

## 04 — Tailscale nodes, tags and policy

**Goal:** remote access without a subnet router, with deny by omission.

- [x] Tailscale on `edge01`, `media01`, `game01` (+ Oracle VM as `tag:vps`, + Windows PC)
- [x] Tags: `tag:edge`, `tag:media`, `tag:game`, `tag:vps`; groups: `group:admins`, `group:minecraft`
- [ ] Policy (in Git as `docs/access/tailscale-policy.md` + the HuJSON file):
  - all members → `tag:edge` on 53, 80, 443
  - `group:minecraft` → `tag:game:25565`
  - `group:admins` → all tags on 22
  - nothing else; use policy `tests` to assert allows **and** denies
- [ ] No subnet routes, no exit node, key expiry decisions documented
- [ ] Admin + backup admin named; offboarding procedure for nodes and test devices

**Done-check:** `VPN-02`/`VPN-03` prepared, Oracle VM cannot reach `game01:22` or `media01:*`.

## 05 — Internal DNS + Split DNS

- [x] Decide D-02 (`home.arpa`, ADR-0002) and D-03 (CoreDNS)
- [x] DNS container on `edge01` (Compose) with records for all hostnames
- [x] Tailscale Split DNS: `home.arpa` (or your domain) → `edge01` tailnet IP (admin, console)
- [x] Local clients: per-device DNS (or the router's DNS) → host outer IP (DNAT 53 → `edge01`)
- [x] Three views (CoreDNS `view`): tailnet → Tailscale IPs; lab (VMs) → `10.27.0.x`;
      local → host outer IP (fixed in `local.zone`; keep it stable with a DHCP reservation)
- [x] VMs resolve `~home.arpa` via `edge01` (systemd-resolved per-domain), the rest via 9.9.9.9

**Done-check:** `DNS-01`.

## 06 — Minecraft on `game01`

- [x] Compose: pinned image + MC version, `EULA=TRUE`, max 5 players, heap ≤ 2G, mem limit 2.5G,
      reduced view/simulation distance, `online-mode=true`, whitelist on, RCON off, named volume
- [x] Port 25565 on the LAN IP and Tailscale IP of `game01` only; nftables allows it, 25575 closed
      (host networking + `services.d/20-minecraft.nft`; RCON and query disabled)
- [x] Whitelist yourself (`.env` on the VM); add yourself to `group:minecraft` (console)
- [ ] One test friend; a non-whitelisted account is refused (MC-02 app layer) — server logs
      (checked 2026-12-08): only the admin's account has ever connected

**Done-check:** `MC-01`, `MC-02`, `VPN-02`, `VPN-03`; world survives `docker compose down && up`.

## 07 — VPN path analysis

- [x] `tailscale status`, `tailscale ping`, `tailscale netcheck` from Windows PC + lab nodes
- [x] … from the phone on 4G (admin) and the Oracle VM (after reinstall)
- [x] Record direct / peer relay / DERP per path — do not force one
- [x] Visibility table: what LAN, ISP, Tailscale, relay and destination each can see
- [ ] Tighten the policy based on what you learned (proposals in §7.4; R-21 decision postponed)

**Done-check:** analysis written in `docs/access/tailscale-policy.md`.

## 08 — Traefik + join page + backend isolation

- [x] Traefik on `edge01` via Compose: static config vs. file-provider dynamic config separated
- [x] Entrypoints on LAN IP and Tailscale IP; dashboard not exposed unauthenticated (disabled until chunk 10)
- [x] Access log on, sensitive query strings not stored (path dropped, headers dropped)
- [x] Join page (own HTML/CSS) as a tiny static container on `media01`, published on LAN IP only
- [x] nftables on `media01`: join-page port only from `edge01` (own forward-hook chain before Docker, instead of `DOCKER-USER`)
- [x] Central security-header middleware

**Done-check:** `WEB-01`, `WEB-02`, part of `PRX-01`, `PRX-03`.

## 09 — Jellyfin behind Traefik

- [x] Media storage: 300 GB data disk on `media01` at `/srv/media` (D-11, runbook "Media storage")
- [x] Jellyfin on `media01`, pinned version, CPU/mem limits, `/srv/media` mounted read-write (D-11), no HW accel
- [x] One or two legal test files (≤ 1 GB) — not in Git
- [x] Traefik route with WebSockets + forwarded headers; `edge01` set as known proxy in Jellyfin
- [x] First-run wizard by the admin (route limited to the admin PC until then), then drop `setup-admin-only`
- [x] Port 8096 only reachable from `edge01`

**Done-check:** direct play works through Traefik; `PRX-02`.

## 10 — Authentik, groups, invite enrollment

- [x] Authentik server + worker + PostgreSQL on `media01`, three Docker networks (apps / authentik / db)
- [x] Initial setup (`akadmin`) by the admin (route limited to the admin PC until then), then drop `setup-admin-only`; TOTP for `akadmin`
- [x] No DB port published; only Authentik reaches PostgreSQL
- [x] Groups `hl-pending`, `hl-players`, `hl-map-viewers`, `hl-media`, `hl-admins`
- [x] Five test identities (pending, player, media, map, admin)
- [x] Invitation-based enrollment flow → user lands in `hl-pending`; single-use, short expiry
- [x] Join page links to the enrollment flow (never to an invite token)
- [x] Lifecycle doc ([identity-lifecycle.md](access/identity-lifecycle.md)): invited → pending → approved → deactivated, with who/audit event/access change

**Done-check:** `IAM-03`, `IAM-04`, `IAM-05`.

## 11 — Jellyfin login via Authentik (LDAP) + lifecycle

The SSO/OIDC plugin did not load on Jellyfin 12 at first (built for 10.11 / .NET 9), so Jellyfin logs in
through an Authentik **LDAP outpost** (D-13). Since 2026-12-08 browsers can also use OIDC single sign-on; the apps stay on LDAP.

- [x] Authentik LDAP provider + bind flow (password only), application `jellyfin` bound to `hl-media`
- [x] LDAP outpost `ak-ldap` as its own container (UID 25902), only on the internal `ldap` network
- [x] Service account `svc-jellyfin-ldap` with search rights on this provider only; app password not in Git
- [x] Official LDAP Authentication plugin `24.0.0.0` (ABI 12.0), auto-update off; only `hl-media` users found
- [x] Break-glass local Jellyfin admin (the wizard admin; password not in repo) — not tied to LDAP
- [x] Test login, wrong password, player/pending/unknown user, deactivation and group removal with a new **and** an existing session, logout, IdP/outpost down
- [x] Admin: log in from a family device over Tailscale (phone, 2026-12-07 — but as the local `Admin`, R-40)
- [ ] Admin: play the test file as an LDAP user (`hl-media`)
- [x] Browser single sign-on through Authentik (OIDC, SSO-Auth plugin `6.4.0.0`, Jellyfin 12 build) next to LDAP — live 2026-12-08 (runbook 11.5)

**Done-check:** `VPN-01`, `JEL-01`, `JEL-02`, `VPN-04`, `IAM-06`.

## 12 — Forward auth: admin app + world map

- [x] Authentik proxy providers (forward_single) on the embedded outpost; outpost path routed with a higher priority in Traefik (D-14)
- [x] Admin app (small nginx page, pinned, shows only user/name/groups) behind forward auth, `hl-admins` + TOTP step-up
- [x] Map web container on `game01` (nginx, 64 MiB of the 256 MB cap), port only from `edge01` (backend_guard on `game01`)
- [x] Map: limited render of the world generated once with uNmINeD (D-15), renderer not running
- [x] Header-spoofing tests on both (no session, with a session, aliased header names, direct backend)
- [ ] `SEC-01` inside variant (non-admin LAN device) — needs a second device, chunk 13

**Done-check:** `IAM-01`, `IAM-02`, `MAP-01`, `MAP-02`, `MAP-03`, `SEC-01`, `SEC-02`.

## 13 — Failure tests, incident report, full matrix

- [x] Stop Authentik / outpost → Jellyfin new login, admin, map fail closed; join page still up (`FAIL-01`, fixed slow fail: INC-01)
- [x] Multi-layer incident report (`docs/operations/incident-report.md`): INC-01, INC-02
- [x] Every test in the matrix has date, identity, action, expected/actual, evidence (demo checks by the admin listed below)
- [x] Final answer to the closing question ([closing-answer.md](process/closing-answer.md))
- [x] Repo check: no secrets, no media, no personal data (history scanned 2026-12-06)
- [x] `SEC-01` inside variant (found and fixed INC-02)
- [x] Admin demo check: break-glass Jellyfin admin (local `Admin`, Jellyfin's own provider) logs in and plays
- [ ] Admin demo checks: test file playback as an LDAP user (JEL-01), media-only Tailscale user vs Minecraft (VPN-03), outside Tailscale user (MC-02), full offboarding incl. Tailscale + whitelist (IAM-06), friend joins (MC-01 friend). VPN-03 and MC-02 were reported done on 2026-12-08 but left no trace in the lab; record them from the denied device

**Done-check:** whole [acceptance test matrix](testing/acceptance-tests.md) PASS.

## 14 — Media requests (admin request 2026-12-06)

The "JellyBridge" setup: family browse and request films/series inside Jellyfin; downloads run
automatically behind it. Decisions D-16, D-17; risks R-36–R-38.

- [x] `auth01` (VMID 120, `10.27.0.20`): baseline, Authentik + LDAP outpost moved from `media01`
  (DB dump/restore, same secret key), Traefik and Jellyfin LDAP repointed, `media01` 5.5 → 4.5 GiB
- [x] `backend_guard` on `auth01`: 9000 only from `edge01`, 3389 only from `media01`
- [x] Seerr, Radarr, Sonarr, Prowlarr, qBittorrent on `media01` (own UIDs, group `media`, limits)
- [x] qBittorrent paths/categories/limits, Radarr/Sonarr root folders + download client, Prowlarr
  linked to both (by API, secrets only on the VM)
- [x] Traefik: `requests.*` (Seerr's own login), `radarr/sonarr/prowlarr/torrent.*` behind forward
  auth (`hl-admins` + TOTP); DNS records in all three views
- [x] JellyBridge `5.3.12.0` installed (checksum from the plugin manifest) and loaded
- [ ] Admin: Seerr setup wizard (Jellyfin admin login), JellyBridge settings, Discover library
- [ ] Admin: indexers in Prowlarr (legal content only, R-26/R-37)
- [ ] Tests DL-01 – DL-05 end to end (a favourite becomes a file in the library)

## 15 — `jollyhome.party` via `vps01` (admin request 2026-12-08, ADR-0008)

Four steps, each with its own done-check and rollback.

**15.1 HTTPS on the new domain (internal only)**
- [x] CoreDNS answers `jollyhome.party` in all three views (same records as `home.arpa`) — live
- [x] Port 443 open on `edge01` and forwarded by `pve-profile home` — live
- [x] Traefik: `websecure` entrypoint on 443, wildcard certificate via Cloudflare DNS-01, HTTP → HTTPS — in Git, tested on spare ports
- [x] `*.home.arpa` → redirect to the same name on `jollyhome.party` — in Git, tested
- [x] Authentik forward-auth providers, Jellyfin published URL, join page on the new names — in Git
- [x] Admin: Cloudflare API token (Zone → DNS → Edit, this zone only) in `.env` on `edge01`
- [x] Admin: Tailscale Split DNS `jollyhome.party` → `edge01` (console)
- [x] Deploy, first certificate (25 s), switch `DOMAIN` — live 2026-12-08
- [ ] Admin: re-point Jellyfin apps (TV, phones) and bookmarks; Seerr → Application URL; one real login with TOTP on `admin`

**Done-check:** every service on `https://<name>.jollyhome.party` with a trusted certificate, from
LAN and Tailscale; old `home.arpa` names redirect; forward auth (IAM-01/02, MAP-01–03) and LDAP
(JEL-01/02) unchanged.

**15.2 Public entry for `join`, `auth`** (`requests` first stayed Tailscale-only; public behind Authentik since 2026-12-08, see 15.3)
- [x] HAProxy on `vps01` (443 SNI passthrough + PROXY protocol, 80 → HTTPS), OCI 80/443 open — live 2026-12-08
- [x] Public Traefik entrypoint on `edge01`: PROXY protocol only from `vps01`, routes only for public names, rate limit — live
- [x] Tailscale grant `tag:vps → tag:edge:8443`; policy tests (allow + deny) — pasted by the admin
- [x] Cloudflare: public records (DNS only, TTL 300) for `join`, `auth`, `mc` → `vps01` — 2026-12-08
- [x] Minecraft via `mc.jollyhome.party` from outside (2026-12-08, after the NXDOMAIN cache expired)
- [ ] Admin: join page and login from a phone on 4G with the public names

**Done-check:** public names work from 4G; admin/map/*arr names do not resolve publicly and a forged Host
header on the public entrypoint gets 404; `vps01` still reaches nothing else.

**15.3 Jellyfin public, behind Authentik** (plan changed by the admin 2026-12-08: forward auth instead of a public Jellyfin login + brute-force block)
- [x] R-40: personal LDAP accounts on every device; `Admin` not used for watching (admin, 2026-12-08)
- [x] R-30 procedure: deactivate + delete Authentik sessions (ends public access) + Jellyfin step for home devices (identity-lifecycle.md, 2026-12-08); test with a real offboarding still open
- [x] Authentik: proxy provider `jellyfin-forward-auth` (`forward_single`, `https://jellyfin.jollyhome.party`), application bound to `hl-media` — live 2026-12-08; no TOTP on the public login (admin, 2026-12-08: password only)
- [x] Traefik: routers `jellyfin-public` + `-outpost` (entrypoint `public` only, forward auth); `websecure` router unchanged — live 2026-12-08
- [x] `jellyfin` in `public-hosts.lst` on `vps01` — live 2026-12-08 (admin chose to go public before R-40; R-40 follows)
- [x] Public record `jellyfin` (DNS only, TTL 300) at Cloudflare — 2026-12-08
- [x] Tests (gate by Claude; real `hl-media` login from a phone on 4G to Jellyfin and Seerr confirmed by the admin, 2026-12-08): from outside, no Authentik session → Authentik login, never Jellyfin; non-`hl-media` user → denied; `hl-media` → Jellyfin web works incl. playback; at home and over Tailscale the apps still work without Authentik

**Done-check:** nobody reaches Jellyfin (or Seerr, `requests`, public the same way since 2026-12-08) from the internet without an Authentik login in `hl-media`. Known limits: without Tailscale only the browser works, at home too (the home router returns the public record): apps and casting need Tailscale; a TV without Tailscale uses the browser (accepted, 2026-12-08).

**15.4 Torrent exit**
- [x] qBittorrent limits: download 5 MiB/s, upload 2 MiB/s (2026-12-08)
- [x] WireGuard on `vps01` (forward table `mcfwd` extended: SNAT, one peer port 51413), OCI UDP 51820 + TCP/UDP 51413 — live 2026-12-08
- [x] gluetun v3.41.3 on `media01`, qBittorrent in its network namespace, kill switch — live 2026-12-08
- [x] Tests: peer IP = Oracle IP; tunnel down → no traffic outside the tunnel; Radarr/Sonarr still reach it (2026-12-08)

## 14+ — Extensions (only after 13)

- ~~TLS: real domain + Let's Encrypt DNS-01~~ → chunk 15 (ADR-0008)
- Monitoring + alerts (CPU/RAM/disk), status page
- Off-site backups of configs + Authentik DB + Minecraft world to the Oracle VM
- ✅ **Public Minecraft via `vps01`** (D-10, main personal goal; live 2026-12-07, MC-03 ✅, MC-04 partly open): players connect to the Oracle public
  IP on TCP 25565, `vps01` forwards over Tailscale to `game01:25565`. Needs: a policy grant
  `tag:vps → tag:game:25565` (and nothing else), the OCI security list + host firewall opened for
  25565, the whitelist + `online-mode` as the real gate, and new tests (public join works,
  non-whitelisted refused, `vps01` still can't reach anything else).
- Oracle VM as real public ingress for `join` (Traefik/Caddy on the VPS → tailnet → `edge01`)
- Automated policy tests in CI (e.g. secret scanning, compose lint)
