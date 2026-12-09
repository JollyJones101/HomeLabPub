# Acceptance tests

One central matrix. IDs are identical to the assignment; wording uses the personal roles
(family = `hl-media`, friend/player = `hl-players`, guest = `hl-pending`, admin = `hl-admins`).

## Test identities

| Identity | Authentik groups | Tailscale | Minecraft whitelist | Device |
|---|---|---|---|---|
| `t-guest` | `hl-pending` | — | no | |
| `t-player` | `hl-players` | `group:minecraft` | yes | |
| `t-family` | `hl-media` | member | no | |
| `t-mapper` | `hl-map-viewers` | member | no | |
| `t-admin` | `hl-admins` | `group:admins` | — | Windows PC |

When one person plays several roles, note which identity/device was used per test (separate
browser profiles + separate Tailscale users or devices).

## Matrix

| ID | Type | Test | Chunk | Status |
|---|---|---|---|---|
| PVE-01 | resource | VMs stay within CPU/RAM/disk budget | 02 | ✅ (baseline 02, all services running 13) |
| SEC-01 | negative | Guest (outside: `vps01`; inside: non-admin LAN device) reaches no internal or management zone — ADR-0003 | 04/12 | ✅ (outside 04; inside 13 after INC-02 fix) |
| SEC-02 | negative | Family or player cannot reach a management interface | 03/12 | ✅ (SSH chunk 03, admin app chunk 12) |
| MGT-01 | positive | Admin reaches the intended VM over SSH | 02 | ✅ |
| VPN-01 | positive | Family member reaches Jellyfin over Tailscale via Traefik and still goes through Authentik | 11 | ✅ (tailnet path from the PC with `t-family`; a real family device is a demo check) |
| VPN-02 | positive | Player reaches `game01` Tailscale node on TCP/25565 | 06 | ✅ |
| VPN-03 | negative | Media-only user does not reach Minecraft | 06 | 🟨 non-group device ✅ (06); media-only second person reported 2026-12-08, no evidence yet (record 2026-12-08) |
| VPN-04 | layered | Player reaches the proxy but Authentik denies Jellyfin; SSH denies without account + key | 11 | ✅ (Jellyfin chunk 11, SSH chunk 03) |
| DNS-01 | positive | Jellyfin, map and Minecraft resolve correctly via Split DNS | 05 | ✅ |
| PRX-01 | positive | Traefik routes Jellyfin, Authentik, admin, join and map | 08–12 | ✅ |
| PRX-02 | negative | Port 8096 not directly reachable for end users | 09 | ✅ |
| PRX-03 | negative | DB, join/map backend ports and Traefik dashboard not broadly reachable | 08–12 | ✅ |
| WEB-01 | positive | Join page reachable without login from LAN and Tailscale | 08 | ✅ |
| WEB-02 | segmentation | Join page runs on `media01`; only `edge01` reaches its backend port | 08 | ✅ |
| JEL-01 | positive | Allowed user logs in through Authentik (LDAP, D-13) and plays a test file | 11 | 🟨 LDAP login ✅ (11); playback works, but so far only as the local `Admin`, never as an LDAP user (record 2026-12-08) |
| JEL-02 | negative | Player without media group gets no Jellyfin access | 11 | ✅ |
| IAM-01 | MFA | Admin app requires `hl-admins` and TOTP | 12 | ✅ |
| IAM-02 | negative | Self-supplied identity header does not bypass forward auth | 12 | ✅ |
| IAM-03 | enrollment | Valid time-limited invite creates an account in `hl-pending` | 10 | ✅ |
| IAM-04 | negative | Invalid, expired or reused invite is refused | 10 | ✅ |
| IAM-05 | least privilege | Pending account gets no Jellyfin, map, Minecraft or admin rights | 10 | ✅ (IdP 10, Jellyfin 11, map + admin 12) |
| IAM-06 | lifecycle | Approval and offboarding change only the intended group, VPN and whitelist rights | 11 | 🟨 Authentik side ✅; existing Jellyfin session needs the Jellyfin step (R-30) |
| MAP-01 | positive | `hl-map-viewers` member sees the map on `game01` via Traefik | 12 | ✅ |
| MAP-02 | negative | Logged-in user without `hl-map-viewers` is denied | 12 | ✅ |
| MAP-03 | segmentation | Map backend not directly reachable; ignores supplied identity headers | 12 | ✅ |
| FAIL-01 | outage | With IdP/outpost down: Jellyfin new login, admin, map fail closed; join page stays up | 13 | ✅ (after INC-01 fix: fails in < 1 ms) |
| DL-01 | authorisation | Seerr login works for `hl-media`, refused for everyone else (its login is the Jellyfin/LDAP check) | 14 | 🟨 (after the admin's Seerr setup) |
| DL-02 | authorisation | Radarr/Sonarr/Prowlarr/qBittorrent UIs only for `hl-admins` with TOTP; no session → login | 14 | 🟨 (redirect to login ✅; logged-in checks by the admin) |
| DL-03 | segmentation | Download backends (`media01` 5055/7878/8989/9696/8090) and `auth01` (9000, 3389) reachable only from their one client | 14 | ✅ |
| DL-04 | function | A JellyBridge favourite becomes a Seerr request; after approval the file lands in `library/` as a hardlink and shows in Jellyfin | 14 | 🟨 Seerr → Radarr → qBittorrent → hardlink in `library/` passed; indexer step and Jellyfin scan open |
| DL-05 | regression | After moving Authentik to `auth01`: all routes, forward auth and the Jellyfin LDAP chain unchanged | 14 | ✅ |
| DL-06 | segmentation | qBittorrent reaches the internet only through the tunnel to `vps01`: peers see the Oracle IP; with the tunnel down nothing leaves `media01` for it; Radarr/Sonarr and the web UI still reach it | 15.4 | ✅ (2026-12-08) |
| MC-01 | positive | Allowed + whitelisted player joins the server | 06 | ✅ |
| MC-02 | negative | Non-allowed external user can't reach Minecraft via Tailscale; RCON unreachable | 06 | 🟨 RCON + non-group ✅ (06); outside user reported 2026-12-08, no evidence yet (record 2026-12-08) |
| MC-03 | positive | Whitelisted player joins through the `vps01` public IP (D-10) | 14+ | ✅ (2026-12-07; Tailscale path for `group:minecraft` re-tested after the policy paste) |
| MC-04 | negative | Through the public IP: non-whitelisted account refused; `vps01` reaches nothing but `game01:25565`; a flood from one IP is limited | 14+ | 🟨 `vps01` isolation ✅; non-whitelisted join + flood limit still to run |

## Test records

Copy this block per execution:

```markdown
### <ID> — <date>
- Executed by:
- Identity / device:
- Preconditions:
- Action:
- Expected:
- Actual:
- Status: PASS | FAIL | BLOCKED
- Evidence (redacted):
- Issue (if deviation):
```

---

### PVE-01 — 2026-12-05 (first measurement)
- Executed by: admin (via Claude Code over SSH)
- Identity / device: `root@pve` from the Windows PC over Tailscale
- Preconditions: 3 VMs + template created, all running, no applications installed
- Action: `qm list`, `free -m`, `pvesm status`, `lvs pve`
- Expected: assigned 5 vCPU, ≤ 10.5 GiB VM RAM, ≤ 75 GB VM disk, host not swapping
- Actual: 5 vCPU assigned (12 threads available); VM RAM 1.5 + 5.5 + 3.5 = 10.5 GiB (balloon
  off); host RAM used 4.9 / 15.4 GiB, swap 0; VM disks 10 + 28 + 12 + 3 (template) = 53 GB
  allocated, thin pool 0.6 % used
- Status: **PASS** for the baseline; repeat under load (Jellyfin + Minecraft) in chunk 09/06
- Evidence: see the measurement row in [resource-budget.md](../architecture/resource-budget.md)

### MGT-01 — 2026-12-05
- Executed by: admin
- Identity / device: `labadmin` with the admin key, Windows PC, jump via `pve` over Tailscale
- Preconditions: VMs booted, cloud-init done
- Action: `ssh -J root@<pve tailscale ip> labadmin@10.27.0.{21,22,23}`; `sudo -n true`
- Expected: key login works, sudo works, password login disabled
- Actual: login ok on all three; `sudo` ok; `sshd -T`: `passwordauthentication no`,
  `permitrootlogin without-password`
- Status: **PASS** (root key login is tightened to `no` in chunk 03)
- Evidence: runbook 02.5 checks

### SEC-02 (SSH part) — 2026-12-05
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC → pve jump host → each VM; plus `edge01` as a "lateral" source
- Preconditions: chunk 03 baseline applied on all VMs
- Action:
  1. `ssh root@<vm>`
  2. temporary user `t-guest` with a **valid** authorized key but not in `sshadmins`, then deleted
  3. TCP 22 to each VM from another VM
  4. SSH with `PubkeyAuthentication=no`
- Expected: all refused; only `labadmin` (in `sshadmins`) from the jump host gets in
- Actual: (1) `Permission denied (publickey)` on all three; (2) `Permission denied` on
  `edge01`; (3) blocked (timeout) for `media01 → edge01`, `edge01 → media01`,
  `edge01 → game01`; (4) no password prompt, `Permission denied (publickey)`
- Status: **PASS** for SSH. Web management surfaces (Proxmox UI from family/player devices,
  Authentik admin, Traefik dashboard) are tested in chunks 04 and 12.
- Evidence: runbook chunk 03 checks 1–4, 8

### DNS-01 (views) — 2026-12-05
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC (tailnet `<ts-pc>` and home LAN), `edge01`/`media01`/`game01`
- Preconditions: CoreDNS on `edge01` (chunk 05), host in `home` profile, VMs on `20-home-arpa.conf`
- Action: query `jellyfin`, `mc`, `pve`, `auth` and `nope.home.arpa` plus `debian.org`:
  tailnet view `-Server <ts-edge01>`, local view `-Server 192.168.0.231`, lab view
  `resolvectl` on each VM
- Expected: each view returns the IPs of its own path; unknown name NXDOMAIN; others forwarded
- Actual: tailnet `jellyfin/pve/mc` → `<ts-edge01>` / `<ts-pve>` / `<ts-game01>`;
  local → `192.168.0.231` for all; lab `auth` → `10.27.0.21`, `mc` → `10.27.0.23`,
  `pve` → `10.27.0.1`; `nope` → "does not exist" in all views (after the fix below);
  `debian.org` resolves; AAAA for `auth` → NODATA
- Status: **PASS** for the views. First run returned SERVFAIL for `nope` (hosts plugin) → fixed
  with `file` zones and retested. Split DNS: see the record below.
- Evidence: runbook chunk 05 checks 1–5; CoreDNS log (`class denial error`)

### DNS-01 (Split DNS) — 2026-12-05
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC, Tailscale client with MagicDNS
- Preconditions: console Split DNS `home.arpa → <ts-edge01>` (`tailscale dns status` shows the
  route; Windows NRPT has `.home.arpa → 100.100.100.100`)
- Action: `Clear-DnsClientCache`, then `Resolve-DnsName <name>` **without** `-Server` for
  `jellyfin`, `map`, `auth`, `mc` and `nope.home.arpa`, plus `debian.org`
- Expected: tailnet-view answers; unknown name NXDOMAIN; normal names unaffected
- Actual: `jellyfin`/`map`/`auth` → `<ts-edge01>`, `mc` → `<ts-game01>`,
  `nope` → "does not exist", `debian.org` resolves via the normal resolver
- Status: **PASS** — DNS-01 complete (service reachability follows in chunks 06/08/09)
- Evidence: runbook chunk 05 check 6

### MC-02 / VPN-03 (partial) — 2026-12-05
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC — admin login, **not** in `group:minecraft`; home LAN + tailnet
- Preconditions: chunk 06 deployed, host in `home` profile, Split DNS active
- Action: TCP connects to `<ts-game01>` / `mc.home.arpa` on 25565 and 25575, and to
  `192.168.0.231` on 25575; `server.properties` check
- Expected: tailnet 25565 denied for a non-group identity; 25575 closed on every path; RCON off
- Actual: tailnet 25565 and 25575 → timeout; LAN 25575 → timeout; `enable-rcon=false`,
  `enable-query=false`, nothing listens on 25575
- Status: **PASS** for RCON and for "tailnet member outside `group:minecraft`". Still to do: a
  media-only identity (VPN-03) and an external user (MC-02) with their own devices.
- Evidence: runbook chunk 06 checks 2–4

### MC-01 / VPN-02 (preparation) — 2026-12-05
- Server side ready: LAN server-list ping returns `26.3`, `0/5`, MOTD `HomeLab`; whitelist on and
  enforced, `online-mode=true`. The join test needs a real Java client, a whitelisted name and a
  member of `group:minecraft` → admin.

### WEB-01 — 2026-12-05
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC, no login, over the tailnet and over the home LAN
- Preconditions: Traefik on `edge01`, join page on `media01`, Split DNS, host in `home` profile
- Action: `curl http://join.home.arpa/` (tailnet) and with `--resolve …:192.168.0.231` (LAN)
- Expected: page shown without any login on both paths
- Actual: 200 (2094 B) via `<ts-edge01>`; 200 via `192.168.0.231`; `style.css` 200 `text/css`
- Status: **PASS**
- Evidence: runbook chunk 08 checks 1–3; Traefik access log (router `join@file`)

### WEB-02 / PRX-03 (join + dashboard) — 2026-12-05
- Executed by: admin (via Claude Code)
- Identity / device: `edge01`, `game01`, `pve` (vmbr1) and the Windows PC (tailnet)
- Preconditions: `backend_guard` on `media01`
- Action: HTTP to `10.27.0.22:8080` from each VM/host; `<ts-media01>:8080` from the PC;
  Traefik dashboard/API paths and ports 8080/8082 on `edge01`; repeat after rebooting `media01`
- Expected: only `edge01` reaches the backend; no dashboard or API anywhere
- Actual: `edge01` 200; `game01`, `pve`, PC: no connection (guard counter 8 drops);
  `/dashboard/`, `/api/rawdata`, unknown host: 404; 8080/8082: no connection. Same after reboot.
- Status: **PASS** (WEB-02). PRX-03 part for join + dashboard PASS; DB and map follow in 10/12.
- Evidence: runbook chunk 08 checks 4–8

### MC-01 / VPN-02 — 2026-12-05
- Executed by: admin (own Minecraft Java client)
- Identity / device: Windows PC, admin's Tailscale login added to `group:minecraft` (console),
  admin's Java account on the whitelist (`.env` + `whitelist add` via the console pipe)
- Preconditions: chunk 06 deployed, Split DNS active
- Action: join `mc.home.arpa` with Java 26.3 over Tailscale
- Expected: join succeeds, and the server sees the Tailscale source IP
- Actual: joined; server log `…[/<ts-pc>] logged in`, i.e. the PC's Tailscale IP (not the LAN)
- Status: **PASS**. Before the group change the same PC got a timeout on 25565 (MC-02/VPN-03
  record), so the grant is what opens the path.
- Evidence: Minecraft server log 21:50:38; runbook chunk 06 check 7

### SEC-01 (outside variant) — 2026-12-06
- Executed by: admin (via Claude Code)
- Identity / device: `vps01` (Oracle, `tag:vps`), over Tailscale
- Preconditions: fresh Ubuntu 24.04.5, joined as `tag:vps`; the policy grants `tag:vps` nothing
- Action: TCP connects from `vps01` to `edge01` 80/53, `game01` 25565/22, `media01` 22/8080,
  `pve` 8006/22; `tailscale status` on `vps01`
- Expected: everything blocked; lab nodes not visible
- Actual: all 8 blocked (timeout). `vps01` only sees the admin's own devices, no lab node at all
  (same netmap effect as in chunk 07).
- Status: **PASS** (outside variant). Inside variant (non-admin LAN device) follows in chunk 12.
- Evidence: probe output in the process log entry of 2026-12-06

### PRX-02 — 2026-12-06
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC (tailnet + LAN), `game01`, `pve`, `vps01`; `edge01` as the allowed source
- Preconditions: Jellyfin published on `10.27.0.22:8096` only, `backend_guard` active
- Action: HTTP `/health` on 8096 directly from every source; `jellyfin.home.arpa` through Traefik
- Expected: only `edge01` (Traefik) reaches 8096; users only get in through `jellyfin.home.arpa`
- Actual: `edge01` 200. PC via `<ts-media01>:8096` and `192.168.0.231:8096`, `game01`, `pve`,
  `vps01`: no connection. Through Traefik from the admin PC: 200 (`/health`), `/` → `/web/`.
  During setup the LAN path gets 403 (`setup-admin-only`), and `vps01` cannot reach `edge01:80`.
- Status: **PASS**
- Evidence: runbook chunk 09 checks 2–4

### IAM-03 / IAM-04 — 2026-12-06
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC over Tailscale (`<ts-pc>`), curl against the flow executor
  API `/api/v3/flows/executor/hl-enrollment/` (same calls the browser makes)
- Preconditions: Authentik 2026.11.0, blueprint `custom/homelab.yaml` status `successful`;
  invitations created in the admin shell: one valid (single use, 15 min), one expired 1 min ago
- Action: start the flow with (a) no token, (b) a random UUID, (c) the expired token, (d) the
  valid token → prompt with a weak password, then a strong one, as `t-guest`; (e) the valid token
  again in a fresh session
- Expected: (a)–(c) denied; (d) weak password refused, then account created in `hl-pending` and
  logged in; (e) denied
- Actual: (a)–(c) `ak-stage-access-denied` "Invalid invite/invite not found"; (d) "password1"
  → prompt again with the policy message; strong password → `xak-flow-redirect` to `/`,
  `/api/v3/core/users/me/` = `t-guest`, groups `[hl-pending]`; (e) denied. Event log:
  `invitation_used` + `model_deleted` (the invitation) with client IP `<ts-pc>` (the real
  client, so the trusted-proxy setting works)
- Status: **PASS**. Finding: Authentik consumes a single-use invitation as soon as the invitation
  stage passes, before the user is created (documented in the lifecycle).
- Evidence: Authentik events; runbook chunk 10 checks

### IAM-05 — 2026-12-06
- Executed by: admin (via Claude Code)
- Identity / device: `t-guest` (`hl-pending`), temporary password set in the admin shell, logged
  in through `default-authentication-flow`; password revoked and sessions deleted afterwards
- Action: GET `/api/v3/core/users/me/`, `/core/users/`, `/core/groups/`,
  `/stages/invitation/invitations/`, `/core/applications/`, `/admin/system/`
- Expected: own profile only; everything else 403; not a superuser
- Actual: `users/me` 200 (`is_superuser: false`, groups `[hl-pending]`); all others 403 "You do
  not have permission". No applications exist yet; Minecraft needs `group:minecraft` + whitelist,
  which enrollment does not touch
- Status: **PASS at the IdP level**. Re-checked per app when Jellyfin (11) and the map/admin app
  (12) are bound to groups.

### PRX-03 (Authentik DB) — 2026-12-06
- Action: `ss -tlpn` on `media01`; TCP 9000/9443/5432 from `game01`; from the Jellyfin container
  to `postgresql:5432` and `authentik-server:9000`; from PostgreSQL to `1.1.1.1`
- Expected: only `10.27.0.22:9000` listens; all probes blocked
- Actual: only `10.27.0.22:9000` (docker-proxy); `game01` blocked on all three (backend_guard
  counter rose); Jellyfin → both blocked (other network); PostgreSQL → "Network unreachable"
  (internal network)
- Status: **PASS** for the DB part

### JEL-01 / JEL-02 / VPN-04 / IAM-05 (Jellyfin) — 2026-12-06
- Executed by: admin (via Claude Code over SSH on `media01`)
- Identity / device: `t-family` (`hl-media`), `t-player` (`hl-players`), `t-guest` (`hl-pending`),
  unknown `t-nobody`; temporary random passwords set in the Authentik admin shell, never printed,
  revoked afterwards
- Preconditions: LDAP provider + outpost (D-13), Jellyfin LDAP plugin 24.0.0.0 configured
- Action: `POST /Users/AuthenticateByName` with `Host: jellyfin.home.arpa` to Traefik
  (`10.27.0.21:80`), i.e. the same route clients use
- Expected: `t-family` 200, not an admin; everyone else 401
- Actual: `t-family` 200, `IsAdministrator: false`, provider `LdapAuthenticationProviderPlugin`
  (Jellyfin user created on first login); wrong password 401 (LDAP "Invalid Credentials (49)");
  `t-player`, `t-guest`, `t-nobody` 401 ("Found no users matching … in LDAP search": the search
  filter only returns `hl-media`; a direct bind for `t-player` was already refused with
  "Insufficient access (50)" by the application policy)
- Status: **PASS** for login (JEL-02, VPN-04 Jellyfin part, IAM-05 Jellyfin part). JEL-01
  playback waits for the chunk 09 test file; VPN-01 from a family Tailscale device later.
  VPN-04 SSH part: see SEC-02 (chunk 03).

### IAM-06 (offboarding, Jellyfin) / FAIL-01 (Jellyfin part) — 2026-12-06
- Identity: `t-family`, two Jellyfin sessions (devices `hl-test-1`, `hl-test-2`)
- Action and actual:

  | Step | New login | Existing session (`/Users/Me`) |
  |---|---|---|
  | baseline | 200 | 200 |
  | Authentik: `is_active = false` | **401** | **200** (survives) |
  | reactivated, removed from `hl-media` | **401** | — |
  | back in `hl-media` | 200 | — |
  | `ak-ldap` stopped | **401** in 0.07 s | 200 |
  | `authentik-server` stopped, outpost up | **401** in 0.05 s | — |
  | everything back | 200 | — |
  | `POST /Sessions/Logout` per token | — | **401** afterwards |

- Expected: new logins follow Authentik at once; outage fails closed
- Status: **PASS** for new logins and fail-closed. **Deviation:** an existing Jellyfin session
  keeps working after deactivation (Jellyfin tokens don't expire and are not checked against
  LDAP). Mitigation in the offboarding steps (disable the Jellyfin user, delete its devices) —
  R-30. The local break-glass admin uses Jellyfin's own provider, so it doesn't depend on LDAP;
  the admin confirms it once while `ak-ldap` is stopped (runbook 11.4).

### IAM-01 / IAM-02 / MAP-01 / MAP-02 / MAP-03 / SEC-02 — 2026-12-06
- Executed by: admin (via Claude Code over SSH on `media01`)
- Identity / device: `t-admin` (`hl-admins`, temporary TOTP device), `t-mapper`, `t-player`,
  `t-family`, `t-guest`; temporary random passwords and the TOTP key in a root-only file on
  `media01`, never printed; all revoked, the TOTP device and 21 sessions deleted afterwards
- Action: a small Python client acting like a browser (cookies, redirects, the Authentik flow API,
  real TOTP codes) against `http://admin.home.arpa/` and `http://map.home.arpa/` through Traefik
- Results:

  | Test | Identity / action | Expected | Actual |
  |---|---|---|---|
  | IAM-01 | `t-admin`: password + TOTP at login, TOTP again at the admin app (step-up) | page | 200, "Signed in as: t-admin" |
  | IAM-01 | `t-admin` with the TOTP device removed | denied | step-up stage: "No (allowed) MFA authenticator configured." |
  | IAM-01 / SEC-02 | `t-mapper`, `t-player`, `t-family`, `t-guest` (logged in) → admin | denied | Authentik "Permission denied", backend never reached |
  | IAM-02 | `t-admin` session + `X-authentik-username: akadmin`, `X_authentik_username`, `X-authentik-groups` | still `t-admin` | page shows `t-admin` |
  | IAM-02 | no session + spoofed `X-authentik-username/-groups`, `Remote-User` (admin and map) | login | 302 to `auth.home.arpa` |
  | IAM-02 | `t-player` session + `X-authentik-groups: hl-map-viewers` → map | denied | "Permission denied" |
  | MAP-01 | `t-mapper` → map | page | 200 (placeholder page, D-15) |
  | MAP-02 | `t-admin`, `t-player`, `t-family`, `t-guest` → map | denied | "Permission denied" |
  | MAP-03 | `media01` → `10.27.0.23:8080`; PC (tailnet) → `game01:8080` | blocked | timeout both; `backend_guard` drop counter on `game01` rose |
  | IAM-02 | PC (tailnet) → `media01:8081` (admin backend) | blocked | timeout |
  | FAIL-01 | `authentik-server` stopped: admin + map without session; map **with** an existing session | fail closed | 500 for all three; join page 200; map session works again after restart |

- Status: **PASS**. MAP-01 at that point only showed a placeholder; see the record below.
- Note: from `edge01` itself a request with a self-made `X-authentik-username` reaches the admin
  backend (expected: Traefik is the trusted proxy). Only admins have a shell on `edge01`.

### MAP-01 (rendered map) — 2026-12-06
- Executed by: admin (via Claude Code)
- Identity / device: `t-mapper` (`hl-map-viewers`), temporary password, revoked afterwards
- Preconditions: world rendered once with uNmINeD (D-15): 1299 chunks of regions
  `r((-2,-1),(0,0))`, 0 failed, 7 s, peak ≈ 220 MiB / 1 CPU in its 1 vCPU / 1 GB container;
  output 1.7 MB (cap 1 GB); renderer container removed afterwards
- Action: login through Traefik + Authentik to `http://map.home.arpa/`, then fetch the map data files
- Expected: the generated map of the lab world
- Actual: 200, uNmINeD page; `unmined.map.regions.js` lists the rendered regions; players file
  empty (no player data exported); page loads only its own files (no external URLs)
- Status: **PASS**

### SEC-01 (inside variant) — 2026-12-06
- Executed by: admin (via Claude Code)
- Identity / device: Windows PC on the home LAN (`192.168.0.x`), addressed as any home device
  would (the host's LAN IP, no Tailscale): the host firewall does not tell LAN devices apart
- Action: TCP to `192.168.0.231` ports 22, 8006, 3128, 111, 85; `https://…:8006`; TCP to the VM
  backends `10.27.0.22:8080/8081/8096/9000`
- Expected: only the published services (80, 53, 25565); no management, no backends
- Actual (first run, profile `home`): **22 and 8006 open, UI 200** → **FAIL** (INC-02). Backends
  unreachable.
- Fix: `home` no longer opens management on `vmbr0`; `home-mgmt` = break-glass (INC-02)
- Re-run: 22 and 8006 closed; 80 open (join 200), 53 answers, 25565 open; backends closed;
  Tailscale → 8006 200. `home-mgmt` opens 8006 (200), `home` closes it again
- Status: **PASS** after the fix

### FAIL-01 — 2026-12-06 (formal run)
- Executed by: admin (via Claude Code over SSH on `media01`)
- Identity: `t-family` with a temporary password (revoked, sessions deleted afterwards);
  anonymous requests for admin/map
- Action: requests through Traefik (`10.27.0.21`) while stopping parts of Authentik

  | State | join | Jellyfin login | admin | map | auth | Minecraft |
  |---|---|---|---|---|---|---|
  | baseline | 200 | 200 (6.4 s) | 302 | 302 | 200 | open |
  | A: `ak-ldap` stopped | 200 | **401** (0.01 s) | 302 | 302 | 200 | open |
  | A restored | 200 | 200 | 302 | 302 | 200 | open |
  | B: `authentik-server` stopped | 200 | **401** (0.02 s) | **000** (> 20 s) | **000** (> 20 s) | 503 | open |
  | C: server + worker + `ak-ldap` stopped | 200 | 401 | 000 (> 20 s) | 000 (> 20 s) | 503 | open |
  | restored | 200 | 200 | 302 | 302 | 200 | open |
  | B again after the INC-01 fix | — | — | **500** (0.0009 s) | **500** (0.0007 s) | — | — |

- Expected: protected routes fail closed, quickly; join page and Minecraft unaffected
- Actual: always closed; before the fix admin/map took 30 s (Traefik forwardAuth timeout,
  INC-01); after the fix < 1 ms. Existing sessions: see the chunk 11 (Jellyfin keeps working,
  R-30) and chunk 12 (map 500) records
- Status: **PASS** (after INC-01)
- Break-glass: the local Jellyfin admin does not depend on LDAP (runbook 11.4); the admin
  confirms that login once in the demo

### PVE-01 — 2026-12-06 (all services running)
- Executed by: admin (via Claude Code)
- Preconditions: every chunk 03–12 service up (Traefik, CoreDNS, Jellyfin, Authentik ×2,
  PostgreSQL, LDAP outpost, admin app, join page, Minecraft, map); idle (no players, no stream)
- Actual: assigned 5 vCPU, VM RAM 1.5 + 5.5 + 3.5 = 10.5 GiB (unchanged); host 12.6 / 15.4 GiB
  used, 2.8 GiB available, no swap pressure, load 1.4; thin pool 2.5 % used.
  `edge01` 361 MiB used (Traefik 160 / 256 MiB), `media01` 1.4 / 5.3 GiB (Authentik server 265 MiB,
  Jellyfin 271 MiB), `game01` 2.6 / 3.3 GiB (Minecraft 2.17 / 2.5 GiB, map 3 MiB); disks 1.9/9.7,
  6.5/28, 3.3/12 GB
- Status: **PASS**. A play + stream run is a demo check (Minecraft heap is already near its
  limit at idle by design: Xms = Xmx).

### PRX-01 / VPN-01 — 2026-12-06
- Executed by: admin (via Claude Code from the Windows PC)
- Action: every route through both entrypoints (LAN `192.168.0.231`, tailnet `<ts-edge01>`
  = `edge01`); Jellyfin login as `t-family` (temporary password, revoked) via the tailnet entrypoint
- Actual: both entrypoints identical: join 200, jellyfin 302 (to `/web/`), auth 302,
  admin 302 and map 302 (to the Authentik login). VPN-01: login 200 over Tailscale,
  `IsAdministrator: false`, provider `LdapAuthenticationProviderPlugin`; wrong password 401;
  `<ts-media01>:8096` (bypassing Traefik) times out; session logged out (204)
- Status: **PASS**

### DL-05 / DL-03 — 2026-12-06 (Authentik moved to `auth01`, download stack up)
- Executed by: admin (via Claude Code over SSH; `auth01` through the `pve` jump host)
- Identity: anonymous requests; `t-family` / `t-player` for the LDAP chain
- Action (DL-05): Authentik DB dumped on `media01` (server, worker, outpost stopped) and restored
  on `auth01`; Traefik `auth.yml` + `middlewares.yml` and Jellyfin's `LDAP-Auth.xml` repointed;
  then every route through Traefik (`Host:` header to `10.27.0.21`)

  | Route | Result |
  |---|---|
  | `join` | 200 |
  | `auth`, `jellyfin` | 302 (unchanged) |
  | `admin`, `map`, `radarr`, `sonarr`, `prowlarr`, `torrent` | 302 to `auth.home.arpa/application/o/authorize/…` (forward auth via `auth01`) |
  | `requests` | 307 to Seerr's `/setup` (not configured yet) |
  | Jellyfin login `t-player` | 401: LDAP search on `auth01` finds no `hl-media` user (correct) |
  | Jellyfin login `t-family` | service account bind ✅ and search finds the user over `media01 → auth01:3389`; the user bind failed only on the password (it was replaced by a temporary one in FAIL-01) |

- Action (DL-03): `curl -m 4` from `game01` and from `edge01` to every new backend port
- Expected: only `edge01` reaches `auth01:9000`; only `media01` reaches `auth01:3389`; only
  `edge01` reaches the `media01` download ports
- Actual: from `game01`: `000` for 5055, 7878, 8090, 9000, 3389; from `edge01`: 9000 `302`,
  3389 `000`, 5055 `200`. Guard counters on `media01` count the dropped probes
- Status: **PASS** (DL-03, DL-05). A positive `t-family` login is left for the admin's demo (password unknown to Claude)

### DL-04 — 2026-12-07 (request → download → library, public-domain film)

- Precondition: Seerr set up by the admin. Indexer test: a public torrent site the admin added did
  not sync to Radarr (Radarr's test search found nothing in its categories), so the first request
  found 0 results. That request (a commercial film) was removed again. Internet Archive could not
  be added: archive.org stalls requests with Prowlarr's user agent.
- Action: requested *Night of the Living Dead* (1968, public domain) in Seerr with quality profile
  "Any" → Radarr added it. Added archive.org's own torrent for the item to qBittorrent by hand
  (category `radarr`, only the 552 MB MP4 selected) → Radarr manual import.
- Result, first try: **FAIL**. The hardlink was refused (qBittorrent writes 0644 files, Radarr is
  another UID, `fs.protected_hardlinks`), Radarr fell back to a copy and was OOM-killed at its
  384 MiB limit halfway through.
- Fix: `UMASK: "002"` on qBittorrent, Radarr and Sonarr; memory limits Radarr/Sonarr 512 MiB,
  Prowlarr 384 MiB. Partial copy removed, import repeated.
- Result, second try: library file and download share inode, link count `2`; Radarr `hasFile`
  true; no OOM.
- Open: the automatic indexer step (needs an indexer that syncs) and the Jellyfin library scan /
  Seerr "available" status (Jellyfin's real-time monitor did not pick up the new folder; needs an
  admin library scan).
- Status: **PARTIAL**

### MC-03 / MC-04 — 2026-12-07 (public Minecraft via `vps01`, D-10)

- Identity / device: the admin's Minecraft client (whitelisted) from outside the tailnet and over
  Tailscale (`group:minecraft`); `vps01` (`tag:vps`) for the isolation checks
- Preconditions: `mc-forward` active on `vps01`; policy grant `tag:vps → tag:game:25565`; OCI
  ingress TCP 25565; `group:minecraft` members restored in the console
- Action: join via the `vps01` public IP; join via Tailscale; from `vps01` TCP connects to
  `game01:22`, `game01:8080`, `edge01:80`
- Expected: both joins work; all three connects blocked
- Actual: both joins work (admin, 2026-12-07); `mcfwd` DNAT and accept counters show the public
  connections; the three connects time out
- Open: a non-whitelisted account through the public IP, and the per-IP flood limit
- Status: MC-03 **PASS**, MC-04 **PARTIAL**

### JEL-01 / VPN-03 / MC-02 / MC-01 friend — 2026-12-08 (admin's demo checks, verified from lab logs)

- Executed by: the admin (checks); verified by reading the lab's own logs
- Sources: Jellyfin activity log, Traefik access log (`edge01`), Minecraft server logs
  (all files since the server was created on 2026-12-05), `tailscaled` journal on `edge01` and
  `game01`, `tailscale status` / `tailscale ping` from `game01`
- Expected: each reported check leaves a trace (playback by an LDAP user; a second Tailscale user;
  a refused or joining second Minecraft account)
- Actual:
  - Jellyfin: users `Admin` (local provider), `t-family` and the admin's own LDAP account. Every playback was by
    `Admin` (browser, phone over Tailscale, TV). LDAP users have logged in (2026-12-06) but never played
    anything → **JEL-01 PARTIAL**; break-glass `Admin` **PASS**; R-40
  - Tailscale: on `edge01` and `game01`, no peer key other than the admin's PC, phone and `vps01`
    since 2026-12-06; no second user in the tailnet now → **VPN-03 / MC-02 outside user: no evidence**
    (a Tailscale deny never reaches the node, so evidence must come from the denied device)
  - Minecraft: the only account that has ever authenticated is the admin's; no "not white-listed"
    refusal in any log → **MC-01 friend and the MC-02 app-layer refusal: not run yet**
- Status: JEL-01 **PARTIAL**, VPN-03 **PARTIAL**, MC-02 **PARTIAL**

### 15.1 HTTPS switch — 2026-12-08 (regression: PRX-01, IAM-02, MAP-02, JEL-02 chain)

- Executed by: Claude, from the admin PC (tailnet path and LAN path via `192.168.0.231`)
- Action: `https://<name>.jollyhome.party` for all ten web names; `http://jellyfin.home.arpa/...`;
  `admin`/`map` without a session and with forged `X-authentik-*` headers (also the `_` alias);
  Jellyfin login with a wrong password; public DNS lookups from `edge01` at `1.1.1.1`
- Expected / actual: trusted Let's Encrypt certificate on every name, status codes as before
  (join 200; auth, jellyfin, forward-auth names 302; requests 307) — **same on both paths**;
  `home.arpa` → 302 to the new name with path + query kept; forged headers → login (302), not the
  backend; wrong password → 401; public DNS → NXDOMAIN for all names
- Not covered here (admin, browser): a full login with TOTP on `admin` (IAM-01) and playback over HTTPS
- Status: **PASS**

### 15.2 public entry — 2026-12-08

- Executed by: Claude, from the admin PC to `vps01`'s public IP over the internet (not the tailnet),
  and from `vps01` itself for the isolation part
- Action: HTTPS by name (SNI) for the three public and five internal names; the bare IP; port 80
  with public and internal Host headers; Authentik `/if/admin` publicly; Traefik access log on
  `edge01` for the public entrypoint; from `vps01` TCP connects to `edge01` 8443/443/80/22/53,
  `media01` 8096/22, `game01` 22/8080/25565
- Expected / actual: join 200, auth 302, requests 307 with a trusted certificate — as expected;
  `/if/admin` 403; jellyfin, admin, map, torrent, radarr and the bare IP refused by HAProxy (TLS
  handshake reset, nothing reaches the house); port 80 → 301 to HTTPS for public names, 404
  otherwise; `edge01` logs the visitor's own public IP (PROXY protocol), not `vps01`; `vps01`
  reaches only `edge01:8443` and `game01:25565`
- Earlier the same day (throwaway Traefik, simulated `vps01`): 200 quick requests from one IP →
  150 × 200, 50 × 429 (rate limit)
- Later the same day: `requests` removed from the public entry (admin decision) → refused at `vps01`, still 307 over Tailscale. Cloudflare records `join`, `auth`, `mc`: resolve at 1.1.1.1 and 9.9.9.9; `requests`, `jellyfin`, `admin` NXDOMAIN; Minecraft TCP on the public IP open
- Minecraft by name from outside: first failed for the admin, then worked at 15:22 (server log: joined via `vps01`). `vps01`'s drop/refuse counters did not move, so the per-IP limits were not the cause: the admin's resolver had cached the NXDOMAIN from before the record existed (the zone's negative TTL is 1800 s). MC-03 by name **PASS**
- Open: `join`/`auth` from a phone on 4G by name (admin)
- Status: **PASS** (by IP + SNI); DNS part open

### DL-06 torrent exit (15.4) — 2026-12-08

- Executed by: Claude, on `media01`, `vps01` and `edge01`
- Action: exit IP from inside the qBittorrent container; qBittorrent's own `last_external_address`;
  TCP connect to `vps01`'s public IP on 51413 from `edge01` (over the home internet); then
  `wg-quick@wg0` stopped on `vps01`, and during the outage: four HTTPS requests from the
  qBittorrent container (by name and by IP) plus a 40 s capture on `media01` of every packet from
  gluetun's address that is not the tunnel itself (UDP 51820) or local; the web UI on
  `10.27.0.22:8090`; `qbittorrent:8090` from Radarr and Sonarr; tunnel started again
- Expected / actual: exit IP = `vps01`'s public IP (media01's own exit is the home IP) — as
  expected; DHT has nodes; peer port reachable from outside (vps01 counter "peer port in" moved);
  tunnel down → every request fails, **0 packets** outside the tunnel, web UI still 200; Radarr
  and Sonarr 200; after the restart the exit IP is the Oracle IP again without restarting any
  container; Minecraft (25565) and the public web entry (`join` 200) unaffected
- Not covered: a real torrent download (no legal test torrent added; R-26/R-37)
- Status: **PASS**

### 15.3 Jellyfin behind Authentik (gate built, not public yet) — 2026-12-08

- Executed by: Claude, from `vps01` straight to `edge01:8443` with a PROXY header (HAProxy does
  not list `jellyfin` yet, so no visitor can get there), plus Authentik's policy engine on `auth01`
- Action: without an Authentik session `/web/`, `/System/Info/Public`, the API login (`POST
  /Users/AuthenticateByName` with a `MediaBrowser` header), a video stream path, `/socket`,
  forged `X-authentik-*` headers; the Traefik access log for those requests; the policy result of
  the new application for every active user; the internal path (`websecure`) for comparison
- Expected / actual: every public request → 302 to the Authentik login; access log
  `OriginStatus 0` (Jellyfin never reached) — as expected. Policy: 2 of 2 `hl-media` users allowed,
  5 of 5 others denied. Internal path unchanged (`/web/` and `/System/Info/Public` 200, no Authentik)
- Note: a Host header with `:8443` gets 404 from Authentik (unknown host); real traffic through
  HAProxy on 443 has no port
- Open: a real browser login as an `hl-media` user from outside incl. playback (after R-40 and
  the public record)
- Status: **PASS** (gate); public part open
- Later the same day (admin: go public now, R-40 afterwards): `jellyfin` added to `public-hosts.lst`
  and a DNS-only record created. From the admin PC over the internet (public IP, real SNI): `/web/`
  and `/System/Info/Public` → 302 to Authentik, certificate valid; the Authentik login page loads
  (200); port 80 → 301 to HTTPS; `requests` still refused at `vps01`. Cloudflare's resolver answers
  the new record. Still open: a real `hl-media` browser login from a phone on 4G incl. playback (admin)
- Admin report afterwards: the Jellyfin **app** fails on home Wi-Fi without Tailscale. Cause checked
  from `pve` (home network): the home router answers `jellyfin.jollyhome.party` with the public
  record, and that path ends at the Authentik login (302), which apps cannot show. Expected limit
  of the design, now documented (ADR-0008); fix per device is Tailscale. Accepted by the admin
  (the TV cannot run Tailscale and uses the browser)

### Network and security sweep — 2026-12-08 (after chunk 15)

- Executed by: Claude, from the admin PC on three paths (internet → `vps01` public IP; home
  network → `192.168.0.231`; tailnet), plus from `vps01`, `media01`, `game01` and `edge01`
- **Internet** (SEC-01 again):
  - TCP open on the public IP: only 22, 80, 443, 25565, 51413 (of 31 common ports tried)
  - 443: only `join` (200), `auth` (302), `jellyfin` (302 to Authentik) pass HAProxy; `requests`,
    `admin`, `map`, `torrent`, `radarr`, `sonarr`, `prowlarr`, unknown names and the bare IP are
    refused at `vps01`
  - an allowed SNI with a forged Host (`admin`, `map`, `torrent`, `requests`, `radarr`) → 404
  - `auth/if/admin/` and Authentik API without a session → 403; `/.git/config`, `/.env` → 404
  - TLS 1.0 and 1.1 refused, 1.2 and 1.3 accepted; Let's Encrypt wildcard certificate
  - headers: CSP, X-Frame-Options DENY, nosniff, Referrer-Policy, Permissions-Policy, no `Server`
    header — **no HSTS** (finding 2)
  - port 80: public names → 301 to HTTPS, others 404
  - public DNS (Cloudflare): `join`, `auth`, `jellyfin`, `mc` resolve; internal names NXDOMAIN
- **Home network** (`192.168.0.231`, `home` profile):
  - TCP open: only 53, 80, 443, 25565; 22 and 8006 closed; lab addresses (10.27.0.x) not routable
  - DNS (`nslookup` straight to the address) answers the `local` view (`192.168.0.231`). Note:
    `Resolve-DnsName -Server` on a PC with Tailscale is answered through Tailscale's Split DNS, so
    it shows tailnet addresses; use `nslookup` for this test
  - protected routes (admin, map, torrent, radarr) → Authentik, also with forged
    `X-authentik-*` headers (IAM-02); old `*.home.arpa` → redirect to the new name
- **Tailnet / segmentation**:
  - admin PC: 22 on the nodes, Proxmox 8006, `edge01` 443/53, Minecraft 25565 — open; Jellyfin,
    qBittorrent, Radarr, Seerr backends on `media01` and the map backend / RCON on `game01` — closed
  - `vps01`: only `edge01:8443` and `game01:25565`; everything else closed (D-10, 15.2)
  - lateral: `edge01` reaches only the Traefik backends (`auth01:9000`, `media01:8096`,
    `game01:8080`); `media01` only LDAP `auth01:3389`; `game01` nothing; no VM reaches another
    VM's SSH or Proxmox (8006/22 on 10.27.0.1 and the tailnet)
  - torrent exit: qBittorrent leaves from `vps01`'s IP, `media01` itself from the home IP (DL-06)
- **Findings**:
  1. `vps01` SSH (22) is open to the whole internet: 549 failed attempts from 41 sources in 24 h.
     Key-only, root and passwords off, `AllowUsers ubuntu`, so no direct risk, but the guide's goal
     was "home IP only, later closed". Admin access works over Tailscale.
  2. No `Strict-Transport-Security` header since the switch to HTTPS (15.1).
  3. An unlisted personal tailnet node (`ai-operations-05`, Linux, admin's account) — to be checked
     by the admin.
- Status: **PASS** for segmentation and exposure; findings 1–3 open

### Seerr public behind Authentik — 2026-12-08

- Executed by: Claude, from `vps01` (gate, before opening) and from the admin PC over the internet
- Action: Seerr made public like Jellyfin (Authentik provider `requests-forward-auth`, application
  `hl-requests-web` for `hl-media`; Traefik `requests-public*` on `public`; `public-hosts.lst`;
  DNS-only record). Then without a session: `/`, `/login`, `/api/v1/status`, the Jellyfin-password
  login `POST /api/v1/auth/jellyfin`, forged `X-authentik-*` headers; port 80; the tailnet path
- Expected / actual: every public request → 302 to Authentik, valid certificate; Seerr got no
  public request (no `OriginStatus` on `requests-public`); port 80 → 301; tailnet unchanged (307 to
  Seerr's own login); public DNS resolves. Policy: the one `hl-media` user allowed, the other denied
- Open: a real `hl-media` login from outside (admin)
- Status: **PASS** (gate)

### Admin report: R-40 and the 4G login — 2026-12-08

- Executed by: the admin (reported in chat; not repeated by Claude)
- R-40: every device moved off the local Jellyfin `Admin` onto personal LDAP accounts
- From a phone on 4G: Authentik login as an `hl-media` user, then Jellyfin and Seerr both work
- Status: **PASS** (admin); closes the open items of the 15.3 gate and the Seerr record above

### Bare domain redirect — 2026-12-08

- Executed by: Claude (throwaway Traefik on `edge01` first, then live)
- Action: `edge01/traefik/dynamic/apex.yml` (router `apex` on `websecure` + `public`, redirect to
  `https://auth.jollyhome.party/`); A record for the apex in the three CoreDNS zones; `jollyhome.party`
  in `public-hosts.lst` on `vps01`; DNS-only A record at Cloudflare (TTL 300, same address as `join`)
- Expected / actual:
  - throwaway Traefik: apex → 302 to auth on both entrypoints; `auth` and a forged `admin` Host
    unchanged (302 / 404)
  - internet (public IP, real SNI): `http://` → 301 to HTTPS → 302 to `auth` → Authentik login 200;
    valid certificate; Cloudflare's resolver answers the apex
  - tailnet: DNS answers `edge01`'s Tailscale address; 302 to `auth`
  - `vps01` → `edge01:8443` with the PROXY protocol: 302 to `auth`
- Not tested: the home path (`192.168.0.231`): `pve` was in the `away` profile at the time
- Status: **PASS**
