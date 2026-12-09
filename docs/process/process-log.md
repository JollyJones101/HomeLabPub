# Process log (procesdossier)

Chronological story of how the environment was built: what was done, why, what failed, how it was
checked, and what changed as a result. Newest entry at the bottom. Link commits, issues, ADRs and
test IDs.

Template:

```markdown
## YYYY-MM-DD — chunk NN: <title>
- Did:
- Why (decision / ADR):
- Problems & failed attempts:
- How I verified the layer is ready (test IDs):
- Sources used (and for what):
- Commits / tag:
```

---

## 2026-12-05 — chunk 00: project start

- Did: read the assignment, set up the repo structure, wrote the architecture overview, roadmap
  (chunks 00–14), first access matrix, test matrix and risk register.
- Why: [ADR-0001](../architecture/decisions/ADR-0001-personal-adaptation.md) — keep the assignment
  core, adapt roles to friends / family / guests and hardware to a bare-metal Proxmox laptop,
  a Windows PC and an Oracle VM.
- Open: decisions D-01…D-08, hardware and LAN inventory.
- Verified: n/a (design only).

## 2026-12-05 — chunk 00: inventory and first decisions

- Did: recorded laptop specs (i7-10750H 6c/12t, 16 GiB, Proxmox VE 9.3.1), LAN `192.168.0.0/24`,
  proposed static block `.20–.29`, wrote the `vps01` setup guide.
- Why: ADR-0002 (`home.arpa`, domain kept configurable), ADR-0003 (guest Wi-Fi unused → Guest zone
  simulated), ADR-0004 (Oracle ARM VM as outside test node on Ubuntu LTS Minimal). Docs in English
  (D-07). Assignment resource cap kept (D-01); with 16 GiB the 10.5 GiB VM allocation is the real
  limit, so RAM pressure is tracked as R-13.
- Open: laptop disk + Ethernet, router gateway + DHCP range, Tailscale account.
- Verified: n/a (design only).

## 2026-12-05 — chunk 00: address conflict found

- Found: the router's DHCP pool covers `.2–.254` (the whole LAN), and the Proxmox host is statically
  on `.231` inside it. Static IPs anywhere in the LAN could collide with a lease.
- Decision: ADR-0005 — shrink the pool to `.100–.254` and use `.20–.29` for the project; move the
  host to `.20` in chunk 01. Per-MAC DHCP reservations were rejected because they make VM
  addressing depend on router state.
- Ethernet confirmed; Tailscale account exists.
- Open: laptop disk size, router change.

## 2026-12-05 — chunk 00: portability redesign

- New requirement: the laptop must work on any network and keep all services reachable.
- Problem: with VMs bridged on the outer network (assignment §5.2), every move changes all VM IPs.
  That breaks the IP-based firewall rules and DNS, and risks collisions on foreign networks.
- Decision: ADR-0006. The VMs go on an internal bridge `vmbr1` (`10.27.0.0/24`) behind the host,
  which NATs outbound and DNATs only 80/53 → `edge01` and 25565 → `game01` (`home` profile).
  Remote access via Tailscale, including on the host (`tag:pve`) for management. This supersedes
  ADR-0005, so no router change is needed. CoreDNS is now favoured (D-03) for split views.
- Alternatives rejected: DHCP VMs on `vmbr0` + Tailscale only (rules by IP break), static VMs on
  `vmbr0` (collisions). `10.20.0.0/16` rejected as the internal range because it is the school lab
  network.
- Disk recorded: 1 TB HDD → performance and handling notes, R-17.
- Risks added: R-14..R-17.
- Later the same day: wrote down why the internal range must not overlap any network the host
  joins (the host routes between both sides). Recorded the long-term goal of public Minecraft via
  `vps01` → Tailscale → `game01` as D-10 / chunk 14, to be built after the assignment's
  Tailscale-group path is tested.

## 2026-12-05 — chunk 01: host inventory and network design

- Did: recorded the host inventory ([vm-inventory.md](../../proxmox/vm-inventory.md)). Wrote the
  portable network config: `interfaces` (vmbr0 DHCP, vmbr1 `10.27.0.1/24`), the nftables ruleset
  `inet homelab` and the `pve-profile` script (home/away + overlap check). Runbook part B added.
- Findings: an unused 477 GB NVMe SSD (likely an old Windows install) → D-09. `rpcbind` and
  `spiceproxy` listening on all interfaces without being needed. A stale `nic1` entry in
  `interfaces`.
- Design choices:
  - Profile switching uses nftables **sets/maps** inside one ruleset, so the profile changes
    without reloading rules.
  - Only our own table is touched (no `flush ruleset`), so Tailscale's rules survive.
  - Boot always starts in `away`.
  - Forward chain drops `vmbr1 → tailscale0`, so VMs cannot use the host's tailnet identity.
  - Hostname mapped to `10.27.0.1` so pmxcfs is independent of the outer IP.
- Verified: `bash -n` on the script; overlap math tested locally (`10.20.0.0/16` ok,
  `10.0.0.0/8` detected, home LAN ok). Host steps not executed yet.

## 2026-12-05 — chunk 01: host networking applied

- Did: part A (repos, upgrade + reboot to kernel 7.0.14-32, lid/sleep, SSH key-only) done by me.
  Part B executed remotely over SSH: `rpcbind` disabled, Tailscale installed (`pve`,
  `tag:pve`, `<ts-pve>`), `vmbr0` → DHCP, `vmbr1` `10.27.0.1/24`, hostname → `10.27.0.1`,
  forwarding on, `inet homelab` firewall + `pve-profile`.
- Why this order: Tailscale before the IP change gave a stable management path. Each risky step
  had a dead-man switch (`systemd-run --on-active=300`) that would undo it without console access.
- Problems:
  1. `tailscale up --advertise-tags=tag:pve` → "requested tags are invalid or not permitted".
     Cause: `tagOwners` was not in the tailnet policy yet. Fixed by adding it, then re-auth.
  2. Retry command died with SSH exit 255. Cause: `pkill -f 'tailscale up'` matched the SSH
     command line that contained that text and killed its own session. Fixed by dropping the pkill.
- Verified:
  - After B3: DHCP lease from the router (`.231` again), `vmbr1` up, Proxmox services active,
    UI 200 on LAN and Tailscale.
  - B5 tests from the PC: `home` → UI + SSH on LAN ok, 3128 and 111 closed; `away` → LAN UI/SSH
    time out, Tailscale UI 200; back to `home` → LAN UI 200.
  - B6 reboot: host back in ~75 s, boots in `away` as designed, Tailscale reconnected,
    forwarding on, listener list as expected.
- Noted: the tailnet is the existing personal one (other devices present). The strict policy in
  chunk 04 will affect them too. Decide then: policy rules that cover them, or a separate tailnet.
- Still open for chunk 01: physical lid-close test. "VM reaches the internet via NAT" moves to the
  start of chunk 02.

## 2026-12-05 — storage decision

- Decision: ADR-0007. All VM storage stays on the HDD (`local-lvm`); the NVMe SSD with Windows is
  not touched. A future block clone of the HDD to a 1 TB SSD is possible without config changes.
- Trade-off accepted: slower disk I/O (R-17), mitigated with VirtIO SCSI single, `iothread` and
  `discard`.

## 2026-12-05 — chunk 02: template and three VMs

- Did: downloaded the Debian 13 `genericcloud` image and verified its SHA512. Built cloud-init
  template 9000 and full-cloned `edge01` (121), `media01` (122), `game01` (123) onto `vmbr1` with
  [scripts/pve-create-vms.sh](../../scripts/pve-create-vms.sh). All first boots finished in about
  110 s.
- Why:
  - Cloud image + cloud-init over a manual ISO install: reproducible in minutes, no installer
    choices to document.
  - Full clones, so no VM depends on the template.
  - VMID `1xx` ↔ IP `.xx` for easy recognition.
  - Public DNS resolvers, because the outer router changes per location (ADR-0006).
- Problems:
  1. Git warned it would turn LF into CRLF on checkout. That would break scripts copied to Linux,
     so I added `.gitattributes` (`eol=lf`).
  2. The public key uploaded from Windows ended in CRLF; Proxmox stored it as `...%0D%0A`, which
     can corrupt `authorized_keys`. Fixed with `sed 's/\r$//'` before `qm set --sshkeys`.
  3. A first clone attempt in an inline PowerShell here-string failed (CRLF → bash syntax error)
     and also had the wrong VMID. Nothing was created; I moved the logic into a versioned script.
- Verified: per-VM checks (runbook 02.5) on all three: identity, sudo, NAT internet (ping +
  HTTPS), DNS, NTP sync, SSH key-only, no pending upgrades. PVE-01 baseline and MGT-01 PASS.
- Found for chunk 03: LLMNR (UDP/TCP 5355) listens on all interfaces; QEMU agent not installed
  yet; timezone UTC; root key login still allowed by the cloud image default.

## 2026-12-05 — chunk 03: VM hardening + Docker

- Did: wrote one idempotent baseline ([scripts/vm-baseline.sh](../../scripts/vm-baseline.sh) +
  [vm-baseline/](../../vm-baseline/)). Applied it to `edge01` first, verified there, then rolled
  it out to `media01` and `game01`. Added `compose.yml` / `.env.example` skeletons per VM.
- Why:
  - One script for all three VMs keeps them identical and reproducible.
  - `AllowGroups sshadmins` makes "only the admin role may log in" explicit, instead of relying on
    nobody else having a key.
  - The firewall allows SSH only from the jump host (and later `tailscale0`), so a compromised
    container host can't SSH sideways to the others.
  - As on the host, our own table only, never `flush ruleset`, because Docker owns its own tables.
- Design point learned: Docker-published ports are DNATed into FORWARD and never hit our INPUT
  chain. The VM firewall therefore can't protect container ports. That work moves to
  `DOCKER-USER` in chunk 08 (R-20).
- Safety: same dead-man rollback as on the host, cancelled per VM after verification.
- Verified: checks 1–9 in the runbook. That includes a negative test with a user who has a
  **valid key** but isn't in `sshadmins` (refused), lateral SSH blocked in three directions,
  Docker hello-world, and a reboot of all VMs (firewall + Docker tables loaded, about 40 s).
  SEC-02 (SSH part) PASS.
- Risks recorded: R-18 passwordless sudo, R-19 shared admin key, R-20 Docker bypass.

## 2026-12-05 — chunk 04: Tailscale nodes, tags and policy

- Did: installed Tailscale on the three VMs and joined them as tagged nodes (`tag:edge`,
  `tag:media`, `tag:game`), each approved by the admin through a one-time login link. Wrote the
  tailnet policy in Git ([tailscale/policy.hujson](../../tailscale/policy.hujson)) and it is now
  applied in the console.
- Why:
  - Tagged nodes are owned by the tailnet, not a person, so offboarding a person never takes
    servers down.
  - Interactive login links instead of auth keys, so no reusable secret exists.
  - `--accept-dns=false`, because `edge01` will be the DNS server.
  - The existing tailnet is shared with personal devices. An `autogroup:self` grant keeps those
    working; tagged lab nodes are excluded from it.
  - No user logins in Git: `group:minecraft` membership lives in the console.
- Two-step rollout: first only `tagOwners` (no behaviour change) so the VMs could join, then the
  full policy after review, with a backup of the old policy kept outside the repo.
- Verified: the console accepted the policy (built-in deny tests pass). The probe script showed
  admin SSH/UI open, backends and lab-to-lab closed, and personal devices still reachable.
- Surprise: the "before" run already showed lab-to-lab denied. The old policy was not
  allow-all. Lesson: test before changing, so you know which effect is actually yours.
- Limitation noted: a timeout can't tell Tailscale from the VM firewall. The built-in policy
  tests cover the Tailscale part.
- Open: Oracle VM as `tag:vps` + SEC-01 outside test, backup admin, user-identity tests.

## 2026-12-05 — chunk 05: internal DNS

- Did: CoreDNS 1.15.0 on `edge01` (Compose, host networking) answers `home.arpa` with three
  views: tailnet → Tailscale IPs, lab (VMs) → `10.27.0.x`, local (via host DNAT) → host outer IP.
  Other names are forwarded. VMs send only `~home.arpa` to `edge01`.
- Why:
  - Same names everywhere (`jellyfin.home.arpa` works on the tailnet, at home and between VMs),
    while the answer always points at a path that actually works from that place.
  - Host networking so CoreDNS sees client IPs and the VM firewall applies.
  - Per-domain resolving on the VMs: if `edge01` is down, updates and image pulls still work.
- Problem: unknown names returned SERVFAIL. Cause: the `hosts` plugin has no SOA and
  deliberately answers SERVFAIL. Fix: authoritative `file` zones; now NXDOMAIN/NODATA.
  Lesson: also test the negative answer, not only the names that should work.
- Verified: all three views from the PC and the VMs, NXDOMAIN, forwarding.
- Then: admin added Split DNS (`home.arpa → <ts-edge01>`); lookups without `-Server` from the
  PC return the tailnet answers. DNS-01 PASS. Open: DHCP
  reservation for the laptop so `local.zone` stays right.

## 2026-12-05 — chunk 06: Minecraft on game01

- Did: vanilla Minecraft 26.3 in Compose on `game01` (itzg image pinned), whitelist on and
  enforced, online mode, max 5 players, RCON/query off, host networking + one firewall rule.
- Why:
  - Host networking so the VM firewall applies (Docker-published ports bypass it, R-20).
  - Console pipe instead of RCON: no admin port at all.
  - Whitelist names and `group:minecraft` members are kept out of Git (personal data).
- Found while checking: the container ran as UID 1000, which is `labadmin` (passwordless sudo)
  on the VM. Moved it to UID 25565, which has no account. Lesson: a "non-root" container user
  is only harmless if that UID means nothing on the host.
- Found: with a 2G heap the container used 2.29 of 2.5 GiB right after start (pre-touched heap +
  off-heap). Heap lowered to 1792M so an OOM kill cannot hit during a save.
- Verified: LAN server-list ping, RCON closed, tailnet denied for a non-group device, world kept
  across `down`/`up`, UID, limits.
- Open (admin, needs a person with a client): add self to `group:minecraft`, whitelist own
  name, then MC-01 / VPN-02 join tests.

## 2026-12-05 — chunk 07: VPN path analysis

- Did: `netcheck`/`ping`/`status` from the PC and the lab nodes; wrote the path and visibility
  analysis in [tailscale-policy.md §7](../access/tailscale-policy.md).
- Found: the PC reaches every lab node directly over the LAN, even the VMs behind the host NAT
  (the masquerade keeps stable ports, `MappingVariesByDestIP: false`). Lab nodes do not see each
  other at all: Tailscale leaves peers without a grant out of the netmap.
- Lesson: "deny" in Tailscale is not only a filter. Peers you may not reach are invisible.
- Open: phone on 4G and Oracle `vps01` paths (need the admin / the reinstall); the R-21 policy
  decision.

## 2026-12-05 — chunk 08: Traefik, join page, backend isolation

- Did: Traefik on `edge01` (host networking, file provider only), a hand-written join page on
  `media01`, and a forward-hook firewall chain so only `edge01` reaches backends on `media01`.
- Why:
  - No Docker provider, so Traefik never gets the Docker socket (that would be root on the VM).
  - Dashboard off, not "protected later": nothing to misconfigure before Authentik exists.
  - The access log drops paths, because Jellyfin and others put tokens in query strings.
  - Own nftables chain instead of `DOCKER-USER`: persistent with the rest of `inet vmfw`, and one
    rule protects every current and future backend on `media01`.
- Found: Traefik warned that alias headers (`X_Auth_User` vs `X-Auth-User`) are passed through.
  This matters once forward-auth headers exist, so it is set to `delete` now.
- Verified: WEB-01 and WEB-02 PASS (also after a `media01` reboot), headers, 404s, log content.
- Lesson: read startup warnings of security components; this one pointed at a real spoofing risk.

## 2026-12-06 — host checks, Oracle reinstall

- Lid-close test done by the admin: the host keeps running. Chunk 01 complete.
- Decision: no DHCP reservation for the laptop. Accepted as R-24 (only the home-network DNS
  view depends on the address).
- Observed: after a reboot the laptop was unreachable from the home network, and the console
  banner showed `10.27.0.1`. Both are by design: the host boots in `away` (Tailscale only),
  and the banner prints the address of the `pve` hostname, which is the internal gateway.
  `pve-profile home` restored LAN access. Lesson: after every reboot at home, run
  `pve-profile home` (or automate it for the known home network).
- Oracle: fresh Ubuntu 24.04.5 LTS (aarch64) installed, to become `vps01` with `tag:vps`.

## 2026-12-06 — vps01 and media storage

- vps01: the admin reinstalled the Oracle VM (Ubuntu 24.04.5), joined it as `tag:vps` and
  removed the old node. Then: SSH hardened (no root, only `ubuntu`), rpcbind disabled (it
  listened on 111 on all addresses; Oracle's iptables rejected it, but a service that is not
  needed should not run), full upgrade.
- SEC-01 outside variant PASS: from `vps01` all lab ports are blocked and no lab node is even
  visible. This closes the "Oracle VM cannot reach game01:22 or media01:*" done-check of chunk 04.
- Media storage decided (D-11): a separate 300 GB thin disk on `media01`, read-write by the
  admin's choice, because download tooling may come later. One filesystem with `library/`,
  `downloads/` and `uploads/`, so moves are instant. Excluded from Proxmox backups.
- Small surprise: the disk did not appear under the by-id name built from its serial, but as
  `…drive-scsi1`. The safety check (serial + size + empty) stopped the format, which is
  exactly what it was for.
- New risks: R-25 (thin overcommit), R-26 (download tooling).

## 2026-12-06 — chunk 09: Jellyfin

- Did: Jellyfin 12.4.0 on `media01` behind Traefik, with its own UID in group `media`, limits,
  named config/cache volumes and the media disk read-write.
- Why the temporary allow-list: Jellyfin's first-run wizard lets the first visitor create the
  admin account. Between "deployed" and "wizard done" every tailnet member could have claimed it,
  so the route only accepts the admin PC until then. Lesson: a fresh web app is most exposed
  before its first login.
- `network.xml` written before the wizard: Traefik is the only trusted proxy, discovery and
  UPnP are off.
- Verified: health through Traefik, 403 for everyone else, PRX-02 (8096 only from `edge01`,
  also from `vps01` nothing).
- Noted for later: the admin's target is media requests inside Jellyfin ("Jellybridge" guide)
  with automated downloads. Not started; roadmap extensions.
- Open (admin): test file and direct-play check.
- Wizard follow-up: the first "done" was not done. The admin user and libraries existed, but
  `StartupWizardCompleted` was still `false`, so the unauthenticated `/Startup/*` API was still
  open. The route stayed closed until the flag was `true`; afterwards `/Startup/User` returns 401.
  Lesson: check the state the application reports, not the impression of the UI.

## 2026-12-06 — chunk 10: Authentik

- Did: Authentik 2026.11.0 + PostgreSQL on `media01`, three networks, own UID, no Docker
  socket; groups and the invitation-only enrollment flow as a blueprint in Git; route
  `auth.home.arpa` limited to the admin PC until the initial setup (same lesson as Jellyfin).
- Started from the vendor compose and removed what this lab does not need: the Docker socket
  (root on the VM, only for managed outposts), 9443, the image UID 1000 (= `labadmin`).
- Why a blueprint: groups and flows are configuration, so they belong in Git like the Traefik
  and nftables files. People and invitations are data and stay out.
- Tests through the same flow API the browser uses: no/bad/expired/reused invitation denied,
  valid one creates `t-guest` in `hl-pending`, weak password refused, pending user gets 403
  on every admin API.
- Surprises: (1) a single-use invitation is consumed when the invitation step passes, not
  when the account is created; the first curl run spent it on a redirect. (2) 2026.x moved
  passwords to `PasswordDevice`; the old `user.set_password` raises an error.
- Setup follow-up: checked in the database, not the UI, before opening: `akadmin` has a usable
  password and a confirmed TOTP device, is the only superuser, and the `initial-setup` flow
  answers "does not apply". Then the allow-list came off (same pattern as the Jellyfin wizard).

## 2026-12-06 — chunk 11: Jellyfin login via Authentik (LDAP)

- Plan was the SSO/OIDC plugin. Its newest build (4.0.0.4) targets Jellyfin 10.11 on .NET 9;
  Jellyfin 12 needs plugins rebuilt for .NET 10, so it can't load. The admin chose LDAP via
  Authentik (D-13): the official LDAP plugin 24.0.0.0 is built for 12.0.
- Did: bind flow, LDAP provider, application and outpost as a second blueprint; the outpost as
  its own container on an internal network only Jellyfin shares; a service account that may
  search only this provider; plugin config written with Jellyfin stopped.
- Tests through Traefik with the real login API: family user in, wrong password / player /
  pending / unknown user out; deactivation and group removal block new logins at once; with
  the outpost or the server down, logins fail closed in well under a second.
- Finding: an open Jellyfin session survives deactivation. Jellyfin tokens don't expire and the
  plugin only checks LDAP at login. Offboarding now has a Jellyfin step (R-30). Lesson: "the IdP
  says no" is not the same as "the app says no"; test the existing session, not only new logins.
- Surprises: (1) `ldapwhoami` is not supported by Authentik; a base-scope search on your own DN
  proves the bind. (2) `docker compose exec -T` inside a `bash -s` script ate the rest of the
  script from stdin; give it `</dev/null`.
- Open (admin): play the test file as an LDAP user; log in from a family device over Tailscale;
  confirm the break-glass admin while `ak-ldap` is stopped.

## 2026-12-06 — chunk 12: forward auth (admin app, world map)

- Did: two proxy providers on Authentik's embedded outpost (no extra container), Traefik
  forwardAuth with a header-stripping step in front, outpost path routers with a higher
  priority; a small admin page on `media01` (hl-admins + TOTP step-up) and a map web container on
  `game01` behind a copy of `backend_guard`.
- Admin page: nginx instead of `traefik/whoami`, because whoami echoes every request header,
  including the session cookie. The page shows only user, name and groups, as plain text.
- Tests with a small browser-like client: real logins through the Authentik flow API with real
  TOTP codes, every group against both apps, spoofed headers with and without a session, direct
  backend access, and Authentik down (500, fails closed; join page stays up).
- Map renderer: Minecraft 26.x stores the world under `dimensions/minecraft/…`, which older
  renderers don't read. uNmINeD supports it but is closed source; the admin declined the download.
  The map page is a placeholder until a renderer is chosen (D-15), so MAP-01 is not complete.
- Surprises: (1) Traefik's file watcher picked up a half-copied `middlewares.yml` and logged
  "middleware does not exist" for a second. Copy dependencies first. (2) The flow API answers a
  skipped MFA stage with a second redirect; a script has to follow redirect chains like a browser.
- Lesson: forwardAuth's `authResponseHeaders` only overwrite the headers Authentik sends back.
  Stripping the rest is a separate, explicit step.

- Follow-up (same day): the admin approved uNmINeD (D-15). One render in a container without
  network, on a world snapshot taken with `save-off`/`save-all`: 1299 chunks in 7 s, ≈ 220 MiB.
  Checked the output before publishing (only local files, no player data); MAP-01 passes.
  Lesson: render a copy, not the live world, so the server never writes under the renderer.
- The admin replaced `akadmin` with a personal superuser account with TOTP and deactivated
  `akadmin`. With one superuser left, SSH + `ak create_recovery_key` is the documented way back.

## 2026-12-06 — chunk 13: failure tests, incidents, matrix

- SEC-01 inside variant **failed** at first: in the `home` profile every home-network device
  reached the Proxmox UI and SSH. A chunk 01 convenience had never been tested against the
  guest-zone decision. The admin chose Tailscale-only management; `home-mgmt` is break-glass
  from the console (INC-02).
- The formal FAIL-01 run showed admin/map hanging for 30 s with Authentik down. Followed the chain
  layer by layer to the VM firewall silently dropping packets once Docker removed the DNAT. A
  reject for `edge01` → backend ports makes it fail in < 1 ms (INC-01). Lesson: measure the
  time to fail, not only the status code.
- Also recorded: PVE-01 with every service running, PRX-01 on both entrypoints, VPN-01 over
  Tailscale. History scan: clean.
- Closing answer written ([closing-answer.md](closing-answer.md)).
- Left for the admin (demo checks with real devices/accounts): test file playback, media-only
  Tailscale user, outside user for Minecraft, full offboarding across Tailscale + whitelist,
  a friend joining, the Jellyfin break-glass login.

## 2026-12-06 — chunk 14: media requests (JellyBridge)

- The admin asked for the "JellyBridge" setup from a video: browse and request inside Jellyfin,
  downloads automated behind it. Checked the plugin first: active project, a Jellyfin 12 build,
  and the open-endpoint issue that a fork mentioned was fixed in v5.0 (endpoints now need admin
  rights).
- The admin's choices: full stack; Authentik on its own VM rather than next to torrent software;
  torrents straight from the home IP. Explained that this is not the same as a browser
  download (peers see the IP, and you upload too) → R-37, legal indexers only.
- Moving Authentik turned out simple because everything was in compose + blueprints + one
  database: dump/restore, same secret key, repoint two Traefik files and one Jellyfin setting.
  Downtime about 5 minutes.
- Problems: LinuxServer images without root need a `/run` tmpfs they own; qBittorrent 5 answers a
  good login with 204 (no "Ok." body) and rejects unknown Host headers, including the internal
  Docker name; `vm-baseline.sh` never started `nftables`.
- Left for the admin: Seerr wizard (needs the local Jellyfin admin), JellyBridge settings,
  indexers, the end-to-end DL-04 run.
- 2026-12-07: "Create Discover library" failed with "Failed to create network folders, unknown
  error". The Jellyfin log had the real reason ("No networks configured"): the plugin makes one
  folder per streaming network and none was ticked under Import Discover Content. Not a
  permission problem. Added the step to runbook 14.5.
- 2026-12-07: first download test (DL-04). The admin's first indexer did not sync and the
  request was a commercial film; I declined to make that work (R-37) and tested with a
  public-domain film from archive.org instead. That found two real bugs: Radarr could not
  hardlink qBittorrent's files (protected_hardlinks + 0644 files → silent copy) and was OOM-killed
  during the copy. Fixed with UMASK 002 and higher limits. archive.org blocks Prowlarr's user
  agent, so a legal automatic indexer is still missing.

## 2026-12-07 — public Minecraft via `vps01` (D-10)

- Did: decided D-10 for plain nftables DNAT + masquerade on `vps01` (no extra daemon; Velocity
  would keep player IPs but changes the server setup). Own table `inet mcfwd`, loaded by
  `mc-forward.service`, per-IP limits; policy grant `tag:vps → tag:game:25565`; admin opened
  TCP 25565 in the OCI security list.
- Why its own table: Oracle's image keeps its rules in iptables and Tailscale adds `ts-*` chains;
  Ubuntu's `nftables.service` would flush both. The forward chain runs before Tailscale's
  `ts-forward`, which on its own would accept anything leaving `tailscale0` once forwarding is on.
- Problem: after pasting the policy, Minecraft over Tailscale stopped working while the public
  path worked. The Git copy has an empty `group:minecraft` (logins stay out of Git), so the paste
  wiped the members. Admin re-added them; a warning now sits above the group in `policy.hujson`.
  Lesson: a "source of truth in Git" that leaves out data still overwrites that data on paste.
- Checks: admin joined through the public IP and over Tailscale (MC-03); from `vps01`,
  `game01:22/8080` and `edge01:80` stay blocked (MC-04, part). Trade-off: the server sees every
  public player as `vps01` (R-39).

## 2026-12-08 — admin demo checks, verified against the lab

- The admin reported a set of demo checks as done (JEL-01 playback, VPN-03, MC-02, the 4G path).
  Before marking them, I checked what the lab itself recorded: the Jellyfin activity log, the
  Traefik access log, the Minecraft server logs and `tailscaled`'s path log on every node.
- Holds up: the break-glass Jellyfin `Admin` logs in and plays; the phone used Jellyfin over
  Tailscale off the home Wi-Fi on 2026-12-07 23:10 and went through DERP (no direct path set up).
- Did not hold up as written:
  - JEL-01: every playback ever was by the local `Admin`, never by an LDAP user. The LDAP login
    works (chunk 11), but "an allowed user plays a file" is still open. This also showed that
    `Admin` is the everyday account on the TV and phone → R-40.
  - `vps01` ↔ `game01` is not "DERP only": `game01` set up a direct path to `vps01`'s public IP
    several times; right now it runs over DERP(ams). The OCI rules allow it only when `game01`
    opens the path.
  - VPN-03, MC-02 and the chunk 06 "test friend / non-whitelisted refusal": only the admin's own
    account has ever reached the Minecraft server, and no second Tailscale user shows up on any
    lab node. A Tailscale deny leaves no trace on the server side, so these need evidence from the
    denied device (a screenshot of the timeout, with the date).
- Also seen: the whole lab booted at 12:12 on 2026-12-08, so any "2026-12-08" check before that
  was really done on 12-07. qBittorrent reports `unhealthy` after the boot (not investigated yet).
- Lesson: "done" from memory is not evidence. The logs answered most questions in minutes and
  corrected three of them.

## 2026-12-08 — chunk 15 start: `jollyhome.party` (ADR-0008)

- The admin bought `jollyhome.party` and wants the apps public through `vps01` and torrents out
  through `vps01`. Proposed and accepted: HTTPS first (internal only), then a public entry that
  passes TLS through untouched, Jellyfin only after R-40/R-30 and brute-force protection, torrents
  last via gluetun + WireGuard to `vps01`. Told the admin the main risk plainly: copyright
  complaints then go to Oracle, which can close the account (and public Minecraft with it).
- Done: qBittorrent download limit 5 MiB/s (it was unlimited). CoreDNS now serves both domains
  from the same zone files; 443 is open on `edge01` and forwarded by the host.
- Prepared and tested, not deployed: Traefik on 443 with a wildcard certificate, redirects from
  port 80 and from `home.arpa`. The test in a throwaway container caught a template error that
  would have taken down every route at once: Traefik drops the whole file provider when one
  file fails.
- Waiting for the admin: the Cloudflare token (the admin puts it on `edge01`; I don't handle it)
  and the Split DNS entry in the Tailscale console.
- Later the same day, after the admin set both: verified the token without reading it (Cloudflare's
  verify endpoint: active, sees only `jollyhome.party`), then switched `edge01`, `auth01` and
  `media01` one at a time. The certificate came in 25 s.
- Problem: forward-auth logins still went to `http://auth.home.arpa`. The embedded outpost's
  `authentik_host` was set by hand in chunk 12 and never made it into a blueprint, so a "domain
  is one variable" design still had one hidden copy. Changed it in `ak shell` and wrote the step
  into the runbook. Lesson: a setting made by hand is configuration Git doesn't know about.
- Also: from the PC, public DNS seemed to answer for `admin.jollyhome.party`. It was the PC's own
  Split DNS. Checked from `edge01` instead: NXDOMAIN everywhere, nothing internal is public.

## 2026-12-08 — chunk 15.2: public entry through `vps01`

- Did: a separate Traefik entrypoint (`public`, 8443) that only `vps01` can reach and that only
  has the three public routes; HAProxy on `vps01` that passes TLS through by SNI allow-list and
  adds the visitor's IP with the PROXY protocol. `vps01` never sees a key or the contents.
- Why a separate entrypoint and an allow-list in two places: a route only becomes public when
  someone adds it on purpose (HAProxy list + router entrypoint + DNS record). A Traefik router
  without an `entryPoints` line would join every entrypoint, so I checked that all of them have one.
- Problems: my first "deny" for Authentik's admin UI allowed `127.0.0.1`, which is exactly where
  the test came from, so the test passed through. Switched to an address no client can have.
  The admin's first OCI rule had the port as *source* port; caught from a screenshot.
- Checks from outside (by IP + SNI): the three names work with the real certificate, everything
  else is refused at `vps01`, `edge01` logs the real visitor IP, `vps01` reaches only 8443 and 25565.
- Waiting: the Jellyfin `Admin` password (Seerr logins check Jellyfin passwords) before the
  public DNS records go live.
- The admin chose to keep `requests` on the tailnet instead (the `Admin` password was not
  changed). Took it out of both allow-lists, then created the Cloudflare records for `join`,
  `auth` and `mc` only. Public resolvers answer those three and NXDOMAIN for everything else.
  Side effect worth having: `mc.jollyhome.party` is now one address for every player, wherever
  they are (CoreDNS answers it inside, Cloudflare outside).
- The admin could not reach `mc.jollyhome.party` from outside at first. Checked hop by hop: public
  DNS right, a real server ping through `vps01` answered, the server log showed no attempt. A
  retry later worked with no change. The resolver had cached "does not exist" from before the
  record (up to 30 min). Lesson: after adding a public name, a failure in the first half hour
  proves nothing; and counters that cover days are weak evidence, compare before and after.

## 2026-12-08 — chunk 15.4: torrent exit through `vps01`

- Did: a plain WireGuard tunnel from a gluetun container on `media01` to `vps01`, and put
  qBittorrent inside gluetun's network namespace. Swarms now see the Oracle IP, not the home IP.
  Each end generated its own private key on the host; only public keys crossed my terminal.
- Why gluetun and not routing on the host: the kill switch lives where qBittorrent lives. If the
  tunnel is down there is simply no route, so a misconfiguration fails closed instead of falling
  back to the home connection.
- Why extend `mcfwd` instead of a second table: its forward chain has policy drop, and in nftables
  a drop in any base chain is final, so a separate table could only add, never allow. One table
  now holds everything `vps01` forwards, and its last counter shows anything else.
- Problem: the throwaway gluetun test could not connect. A capture on `vps01` showed no packets at
  all, which pointed at the OCI security list rather than my rules; after the admin added the
  rules it connected on its own. Also found in advance that Oracle's iptables `FORWARD -j REJECT`
  would have dropped the tunnel even with nft allowing it (Minecraft only works because
  Tailscale's `ts-forward` accepts traffic leaving `tailscale0`).
- Kill switch test: stopped WireGuard on `vps01` and captured on `media01` everything from
  gluetun that was not the tunnel: 0 packets while qBittorrent tried to connect. The web UI kept
  working (it is local traffic), and the tunnel came back by itself.
- Not tested: a real download, because I had no torrent we have the rights to at hand.
## Reflection (fill in at the end)

- What would I do differently?
