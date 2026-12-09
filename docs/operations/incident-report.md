# Incident reports

Format per the assignment (§6.12): symptom and impact, expected behaviour, hypotheses in order,
commands/logs/events, root cause, fix, post-checks, prevention, follow-up. Logs are shortened
and contain no tokens, cookies, passwords or public IPs.

---

## INC-01 — Admin app and map hang for 30 s when Authentik is down

| | |
|---|---|
| Date | 2026-12-06, 21:30–21:40 (chunk 13, during the formal `FAIL-01` run) |
| Found by | the FAIL-01 test table (Claude Code for the admin) |
| Layers | DNS → Traefik on `edge01` → forwardAuth → Authentik embedded outpost on `media01` → VM firewall (`inet vmfw`) → Docker port publishing |
| Severity | low: fails closed (no content leaks), but a hanging page looks like the lab is broken |

### 1. Symptom and impact

With `authentik-server` stopped, `http://admin.home.arpa/` and `http://map.home.arpa/` gave no
answer within 20 s (`curl` exit 28, `000`). The same test in chunk 12 had returned `500` at once.
Jellyfin login and the join page answered immediately. Impact: every visitor of the admin app or
the map waits ~30 s for an error page during an Authentik outage or restart.

### 2. Expected behaviour

FAIL-01: with the IdP or outpost down, protected routes **fail closed quickly**; the join page
stays up. "Closed" was met; "quickly" was not.

### 3. Hypotheses, in the order checked

| # | Hypothesis | Check | Result |
|---|---|---|---|
| H1 | DNS: `admin`/`map` resolve to something else | the test calls Traefik directly (`Host:` header to `10.27.0.21`), DNS not involved; the `join` row on the same IP answered in 2 ms | rejected |
| H2 | Traefik itself hangs (reload, routing) | `join` and `auth` answered in ms; `auth` gave `503` (no healthy backend) right away | rejected |
| H3 | Traefik's forwardAuth call to `10.27.0.22:9000` hangs | `curl -m 120` through Traefik: `500` after **30.0 s** = Traefik's forwardAuth timeout | confirmed: the auth call, not the app |
| H4 | Nothing on `10.27.0.22:9000` answers at all, not even with a refusal | from `edge01`: `curl -m 10 http://10.27.0.22:9000/` → `000` after 10 s (timeout, no "connection refused"); on `media01`: `ss -tlnp` shows no listener on 9000 | confirmed: SYNs vanish |
| H5 | Why no RST? The VM firewall drops them | `inet vmfw` input has `policy drop` and no rule for 9000; Docker's DNAT for 9000 only exists while the container runs | **root cause** |

### 4. Commands and evidence (shortened)

```text
# media01, server stopped
$ sudo ss -tlnp | grep 9000          -> (nothing)
# edge01
$ curl -s -o /dev/null -m 10 -w "%{http_code} %{time_total}s" http://10.27.0.22:9000/
000 10.002301s
$ curl -s -o /dev/null -m 120 -w "%{http_code} %{time_total}s" -H "Host: admin.home.arpa" http://10.27.0.21/
500 30.001548s
# FAIL-01 table before the fix
B: authentik-server stopped  join 200 (0.0017s)  jellyfin-login 401 (0.02s)  admin 000 (20.0s)  map 000 (20.0s)  auth 503 (0.001s)
```

Why chunk 12 saw a fast `500` is not proven. Most likely Traefik still held an open keep-alive
connection to the old container, which failed at once when the container went away. A new
connection to a fully stopped container gets no answer at all, which is the normal case.

### 5. Root cause

A published container port is DNATed by Docker in PREROUTING and goes through FORWARD; the VM's
`inet vmfw` input chain never sees it. When the container stops, Docker removes the DNAT, so the
same packet now goes to INPUT. There the default `policy drop` discards it silently. Traefik's
forwardAuth client then waits for its 30 s timeout before it answers `500`. The firewall and
Docker are each correct; together they turn "service down" into "black hole".

### 6. Fix

`services.d/30-backend-guard.nft` on `media01` and `game01` now ends with a reject for the
published backend ports, from `edge01` only:

```nft
add rule inet vmfw services ip saddr 10.27.0.21 tcp dport { 8080, 8081, 8096, 9000 } reject with tcp reset   # media01
add rule inet vmfw services ip saddr 10.27.0.21 tcp dport 8080 reject with tcp reset                         # game01
```

The rule only matches when the container is down (otherwise the packet takes FORWARD). Other
sources still get a silent drop (the backend ports stay invisible to them, MAP-03 / PRX-03).

### 7. Post-checks

| Check | Result |
|---|---|
| all routes with everything up | join 200, jellyfin 302, auth 302, admin 302, map 302 (unchanged) |
| `authentik-server` stopped → admin, map | `500` in 0.0009 s and 0.0007 s |
| map container stopped (Authentik up), no session | `302` to the login (forward auth runs first), 0.002 s |
| `backend_guard` still drops non-edge sources | drop rule present; MAP-03 probes from `media01` still time out |

### 8. Prevention

- FAIL-01 measures the **time** to fail, not only the status code.
- Any new published backend port is added to the reject list in the same change as the
  compose service (runbook check).

### 9. Follow-up

- [x] Rule on both VMs, in Git, runbook updated (chunk 13).
- [ ] Extension 14+: monitoring alert when `authentik-server` is unhealthy, so an outage is seen
  before users report it.

---

## INC-02 — Proxmox management reachable from every home-network device (SEC-01)

| | |
|---|---|
| Date | 2026-12-06, 21:20 (chunk 13, SEC-01 inside variant) |
| Layers | home LAN → Proxmox host firewall (`inet homelab`, location profile) → host SSH / web UI |
| Severity | medium: the management zone was reachable on the network level; logins still needed the SSH key or the Proxmox password |

1. **Symptom / impact:** from a home-network device, `192.168.0.231:22` and `:8006` were open
   and the Proxmox UI answered `200`. Any guest phone or laptop on the home Wi-Fi could try to log in.
2. **Expected:** a non-admin LAN device reaches only the published services (web 80, DNS 53,
   Minecraft 25565), never management (ADR-0003, matrix row 15).
3. **Hypotheses:** (a) the VM firewall is wrong → no: VM backends (`10.27.0.22:8080/8081/8096/9000`)
   were unreachable from the LAN; (b) the host's Tailscale rule leaks → no: the rule is per
   interface; (c) the `home` profile opens management on `vmbr0` → **yes**.
4. **Evidence:** `pve-profile status` = home; `nft list set inet homelab mgmt_ifaces` =
   `{ "vmbr0", "tailscale0" }`; `scripts/pve-profile.sh` `set_home` added `vmbr0`.
5. **Root cause:** a design choice from chunk 01: at home, management on the LAN was a
   convenience fallback. It contradicted the guest-zone decision (ADR-0003), and no test
   covered it until SEC-01's inside variant.
6. **Fix (admin decision 2026-12-06):** `home` keeps only the port forwards; management is
   Tailscale-only everywhere. A new `pve-profile home-mgmt` opens LAN management temporarily,
   as break-glass from the laptop console.
7. **Post-checks:** LAN → 22 and 8006 closed; LAN → 80 (join 200), 53 (answers), 25565 open;
   Tailscale → 8006 `200`; `home-mgmt` opens 8006 (200) and `home` closes it again.
8. **Prevention:** SEC-01 inside runs after every change to `pve-profile` or the host firewall.
9. **Follow-up:** risk R-35 (break-glass mode left on by mistake) accepted; `pve-profile status`
   shows "BREAK-GLASS" loudly.
