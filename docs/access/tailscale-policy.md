# Tailscale policy

Policy file: [tailscale/policy.hujson](../../tailscale/policy.hujson) (source of truth; pasted
into the admin console → **Access controls**).

## 1. Role of Tailscale here

Tailscale gives **network reachability** from outside the laptop's network. It is not where web
authorisation happens:

| Tailscale identity | DNS + Traefik on `edge01` (53/80/443) | Minecraft `game01:25565` | SSH / Proxmox UI |
|---|---|---|---|
| Any tailnet member (family, friends, guests with a Tailscale login) | allowed; **Authentik decides** what they see | denied | denied |
| Member of `group:minecraft` | allowed; Authentik decides | **allowed** | denied |
| Tailnet admin (me) | allowed; Authentik decides | only if also in `group:minecraft` | allowed |
| `tag:vps` (Oracle `vps01`, public entry) | only TCP 8443 (Traefik `public`, ADR-0008) | **allowed** (D-10: forwards public players) | denied |
| Lab nodes among themselves (`tag:edge/media/game/pve`) | denied over the tailnet; they talk over `vmbr1` | denied | denied |

Anything not listed is denied by omission.

## 2. Nodes and tags

| Node | Tag | How it joins |
|---|---|---|
| `pve` (Proxmox host) | `tag:pve` | `tailscale up --hostname=pve --advertise-tags=tag:pve --accept-dns=false` |
| `edge01` | `tag:edge` | `tailscale up --hostname=edge01 --advertise-tags=tag:edge --accept-dns=false` |
| `media01` | `tag:media` | same pattern |
| `game01` | `tag:game` | same pattern |
| Oracle VM | `tag:vps` | chunk 04+ (see [oracle/vps01.md](../../oracle/vps01.md)) |

- Tagged nodes belong to the tailnet, not to a person, and their node keys don't expire.
- `--accept-dns=false` on lab nodes: they keep their own resolver config. `edge01` is the DNS
  server for the lab names since chunk 05; tailnet clients reach it through **Split DNS**
  (console → DNS → custom nameserver `<ts-edge01>`, restricted to `jollyhome.party` since
  chunk 15; `home.arpa` before that).
- No `--advertise-routes`, no `--advertise-exit-node`: no subnet router (assignment §6.4).
- Joining uses an interactive login link (approved by an admin), not a stored auth key, so no
  reusable secret exists.

## 3. Grants, mapped to the access matrix

| Grant | Matrix row | Test |
|---|---|---|
| `autogroup:member → autogroup:self : *` | — (keeps personal devices working) | — |
| `autogroup:member → tag:edge : 53, 80, 443` | 1 | VPN-01, DNS-01 |
| `group:minecraft → tag:game : 25565` | 10 | VPN-02, MC-01 |
| (nothing else to `tag:game:25565`) | 11 | VPN-03, MC-02 |
| `autogroup:admin → all lab tags : 22`, `→ tag:pve : 8006` | 13 | MGT-01 |
| (nothing for non-admins to 22/8006) | 14 | SEC-02, VPN-04 |
| `tag:vps → tag:game : 25565` (D-10, public Minecraft) | 23 | MC-03, MC-04 |
| `tag:vps → tag:edge : 8443` (ADR-0008, public web entry) | 25 | 15.2 public entry |
| (nothing else from `tag:vps`) | 20 | SEC-01 |

Defence in depth: even when Tailscale allows a flow, the VM firewall (`inet vmfw`) still only
opens SSH from `tailscale0` and the jump host, and `sshd` only accepts the `sshadmins` group.

## 4. Policy tests

The `tests` block in the policy makes the console **refuse to save** a policy that would open
denied paths (outside node, lab-to-lab). Tests with real user logins (admin → `tag:pve:8006`
accept; a non-admin test user → `tag:game:25565` deny) are added in the console only, because
Git must not contain personal logins.

## 5. Administration and lifecycle

- Tailnet owner/admin: me. Backup admin: `<to decide>`. Assignment §6.4 asks for one;
  for a personal tailnet this is a trusted person with an admin role.
- Each person uses their own login; accounts are never shared.
- Granting Minecraft: add the friend's login to `group:minecraft` in the console. This is
  separate from the Minecraft whitelist and from Authentik groups (IAM-06).
- Offboarding a node: `sudo tailscale logout` on the node, then remove it in the console
  (Machines → … → Remove).
- Offboarding a person: remove from `group:minecraft`, then remove the user or their devices.

## 6. Existing personal devices

The tailnet already contains personal devices (PC, phone, other servers). The
`autogroup:self` grant keeps them reaching each other as before. What changes: they no longer
reach tagged lab nodes except as described in §1.

## 7. Path analysis and visibility (chunk 07)

Measured 2026-12-05 (laptop at home, `home` profile) with `tailscale netcheck`,
`tailscale ping` and `tailscale status --json`. Public IPs and ports are redacted. Nothing was
forced: Tailscale picks the path itself.

### 7.1 NAT situation per node

| Node | UDP | MappingVariesByDestIP | Port mapping (UPnP/PCP) | Nearest DERP |
|---|---|---|---|---|
| Windows PC | yes | false ("easy" NAT) | none | Paris |
| `pve` | yes | false | none | Amsterdam |
| `game01` (behind the host's NAT **and** the router's) | yes | false | none | Amsterdam |

`MappingVariesByDestIP: false` on both sides means NAT traversal can work even across two NAT
layers: the host's nftables masquerade keeps a stable source port per flow.

### 7.2 Paths

| From → to | Path | Endpoint used | RTT | Note |
|---|---|---|---|---|
| PC → `pve` | **direct** | LAN `192.168.0.x:41641` | 1 ms | same LAN |
| PC → `edge01` / `media01` / `game01` | **direct** | LAN `192.168.0.231:<random port>` | 1 ms | the VM's WireGuard flow leaves through the host masquerade; replies come back via conntrack |
| personal devices → lab (chunk 04) | DERP `ams` at first | — | — | before the direct path is set up, or when hole punching fails |
| lab node → lab node (`edge01` → `game01`) | **none** | — | — | "no matching peer": without a grant, the other node is not even in the netmap |
| phone off-LAN (4G) → `edge01` | **DERP** (no direct path set up), 2026-12-07 23:09–23:18 | — | — | Jellyfin session from `<ts-phone>`; `edge01`'s log shows no direct endpoint until the phone was back on the home Wi-Fi at 23:51 (then direct `192.168.0.120`). Carrier NAT on 4G is usually "hard", so DERP is expected |
| Oracle `vps01` ↔ `game01` | **direct when hole punching works, else DERP `ams`** | direct: `vps01`'s public IP `:41641` | DERP 30 ms | `game01`'s log shows the direct path 7× between 2026-12-07 18:04 and 2026-12-08 12:45; a `tailscale ping` on 2026-12-08 12:55 went via DERP(ams), 30 ms. The OCI security list has no UDP 41641 inbound, so only `game01` can open the path (outbound from `game01`, stateful return); whether it holds depends on timing |
| Peer relay | not used | | | would need a tagged relay node + grant; DERP is the fallback |

Peer visibility (netmap): every lab node only sees the admin's own devices (`MSI`, `DESKTOP-…`,
`Galaxy S10`, `ai-operations-05`, the old Oracle instance). They see each other **not at all**.
This is stronger than a firewall deny: a lab node cannot even learn another lab node's key or
endpoint.

To repeat a measurement:
```powershell
& "C:\Program Files\Tailscale\tailscale.exe" netcheck
& "C:\Program Files\Tailscale\tailscale.exe" ping -c 5 game01   # "via DERP(ams)" or "via <ip:port>"
```

### 7.3 Who can see what

| Observer | Sees | Does not see |
|---|---|---|
| Local network (home LAN, café Wi-Fi) | that a device sends UDP (WireGuard) to certain IPs/ports, timing and volume; lookups of Tailscale's control servers; HTTPS to DERP on 443 when relayed | contents, Tailscale IPs, which service (Jellyfin vs. Minecraft) |
| ISP | the same at a larger scale: both public endpoints of a direct path, or "talks to a Tailscale DERP server" | contents, service, user |
| Tailscale (coordination server) | nodes, users, tags, public keys, endpoints (public IPs), OS/version, the policy, the DNS config (Split DNS `jollyhome.party → edge01`) | traffic contents: private WireGuard keys never leave the device. Flow logs only if enabled (not used) |
| DERP relay (Tailscale) | encrypted packets, the node public keys / IPs on both sides, timing and volume | contents (end-to-end WireGuard) |
| Peer relay (own node, not used) | the same as DERP, but on infrastructure we run | contents |
| Destination (`edge01`, `game01`) | decrypted traffic, source Tailscale IP → node and user (`tailscale whois`); the application sees its own login (Minecraft username, later Authentik user) | nothing else on the client |

Conclusion: Tailscale hides contents from everyone between the devices, but **metadata** (who
talks to whom, when, how much) stays visible to the coordination server and, on relayed paths,
to DERP. Access control is decided by the policy before any packet flows; application identity
(whitelist, Authentik) is a second, independent layer.

### 7.4 What this means for the policy (proposals, not applied)

1. Lab-to-lab is already impossible on the tailnet. Traffic between VMs only runs over vmbr1,
   where `inet vmfw` controls it (Traefik → backends in chunk 08). No change needed.
2. The old Oracle instance is a peer of every lab node, and the admin grants apply to it (R-21).
   Options: reinstall it as `tag:vps` (planned), or limit the admin grants to a tagged admin
   workstation / a posture condition. **Admin decision, postponed.**
3. Each player device's path only matters for latency (direct is best; DERP adds a detour via the relay city, here
   Amsterdam/Paris). No policy impact. Measure once with the phone on 4G.

## 8. Results (2026-12-05)

Nodes joined with interactive admin approval: `pve` <ts-pve> (`tag:pve`), `edge01`
<ts-edge01> (`tag:edge`), `media01` <ts-media01> (`tag:media`), `game01` <ts-game01>
(`tag:game`). Tailscale 1.106.4 everywhere.

The console accepted the policy, so all built-in `tests` passed (outside node and lab-to-lab
denies). Reachability probes with [scripts/ts-policy-tests.sh](../../scripts/ts-policy-tests.sh)
from the admin PC, after applying the strict policy:

| Probe | Result | Meaning |
|---|---|---|
| PC (admin) → `edge01:22` | open | admin SSH over Tailscale |
| PC (admin) → `pve:8006` | open | admin Proxmox UI over Tailscale |
| PC (admin) → `edge01:80` | timeout | allowed by Tailscale, dropped by `vmfw` until Traefik exists (chunk 08) |
| PC (admin) → `media01:8096` | timeout | no grant to backends |
| PC (admin) → `game01:25565` | timeout | admin is not in `group:minecraft` |
| `edge01` → `media01:22` | timeout | no lab-to-lab over the tailnet |
| `edge01` → `pve:8006` | timeout | lab nodes can't reach the host UI |
| `game01` → `edge01:22` | timeout | lab-to-lab |
| PC → own devices (`ai-operations-05`, `instance-…`) tcp/22 | open (via DERP ams) | `autogroup:self` keeps personal use working |

The run *before* the strict policy gave the same results for these probes: the previous policy
already denied lab-to-lab traffic. The strict policy makes it explicit and testable, and adds the
Minecraft group and the outside-node rules.

Limits of this probe: "timeout" can come from Tailscale **or** the VM firewall (`vmfw` drops
silently). The built-in policy tests isolate the Tailscale part. Port 25565 is re-tested with a
running server and a real `group:minecraft` member in chunk 06 (VPN-02/03, MC-02).

Still open:
- Oracle VM: the existing `instance-20260616-1241` is an old setup, owned by the admin user (so it has admin reach, R-21). It will be reinstalled fresh as `vps01` with `tag:vps` later; SEC-01 (outside variant) waits for that;
- name a backup admin;
- add user-identity tests in the console (admin accept, non-admin deny).
