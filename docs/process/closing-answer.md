# Closing question

> Why do the public join page, Jellyfin, the group-bound world map and Minecraft need different
> security layers, and how do we prevent registration, VPN access, a reverse proxy or a
> successful login from giving more trust than intended?

## 1. Different services, different risks

Each service answers a different question, so each needs its own layers. The common rule
(README): **reachable ≠ authenticated ≠ authorised ≠ allowed into this app.**

| Service | What is at stake | What it may trust | Layers in this lab |
|---|---|---|---|
| **Join page** | nothing secret; it must work for people who have no account yet | nobody: everything on it is public | Traefik only, static nginx without a login, read-only, own UID; backend port reachable only from `edge01`; no invitation token ever on the page (WEB-01/02, IAM-04) |
| **Jellyfin** | private media, used on TVs and phones that cannot do browser redirects or MFA | an `hl-media` identity, checked live at every login | network (LAN or tailnet) → Traefik (the only way in, 8096 closed: PRX-02) → Jellyfin → LDAP bind against Authentik, group `hl-media` only (D-13, JEL-01/02) |
| **World map** | a view of the friends' world; low value, but only for approved viewers | an Authentik session **plus** membership of `hl-map-viewers` | network → Traefik → `strip-identity` → forward auth (embedded outpost) → group binding → static backend on another VM (`game01`), reachable only from `edge01` (MAP-01/02/03, IAM-02) |
| **Admin app** | the most trust: lab administration | `hl-admins` **and** a fresh TOTP code | as the map, plus a TOTP step-up for every new admin session; no TOTP device = denied (IAM-01) |
| **Minecraft** | a game protocol, not HTTP: no reverse proxy or web login can sit in front of it | a Microsoft account on the whitelist, arriving through the right network path | LAN direct, Tailscale where **only** `group:minecraft` reaches TCP/25565, or the public IP of `vps01` (forwards only 25565, rate-limited, D-10); then online-mode + whitelist; RCON off (VPN-02/03, MC-01/02/03/04) |

One set of layers for everything would either lock out the join page (which must be open) or
under-protect the admin app (which needs MFA). Minecraft also cannot use the web stack at all.

## 2. Keeping each step from trusting too much

**Registration ≠ access.** An invitation is single-use and short-lived. It creates an account in
`hl-pending`, which has no app, no admin API and no Minecraft access (IAM-03/04/05). Rights come
only when the admin adds a group, one service at a time (identity-lifecycle.md).

**VPN access ≠ application access.** Tailscale gives reachability to `edge01` (web + DNS) and
nothing else. Being on the tailnet doesn't get you into any app: every protected route still asks
Authentik (VPN-01, VPN-04). The one service Tailscale authorises is Minecraft, and only for
`group:minecraft`, only to port 25565. Even then the whitelist decides who plays. The public
entry on `vps01` makes this explicit: there, reachability is open to anyone on the internet, so
the whitelist is the only gate between "can connect" and "can play" (R-39); `vps01` itself may
reach nothing but that one port. No lab node can
reach another over Tailscale, management is admin-only, and the VMs cannot borrow the host's
tailnet identity.

**The reverse proxy isn't a trust anchor for clients.** Traefik routes, but it doesn't vouch for
what a client sends:
- it deletes client-supplied identity headers (and aliased spellings) before forward auth (IAM-02);
- it uses its own `X-Forwarded-*` values (`trustForwardHeader: false`);
- the backends accept connections only from `edge01` (`backend_guard`, PRX-03, MAP-03).

Being "behind the proxy" therefore means nothing unless Authentik's answer is attached. When
Authentik is down, the proxy fails closed, quickly (FAIL-01, INC-01).

**A successful login ≠ every service.**
- Each app has its own group binding, so a valid login without the right group gets "Permission
  denied" (MAP-02, JEL-02).
- The admin app asks for TOTP again even when the user is already logged in (IAM-01).
- No `hl-*` group is an Authentik superuser.
- Jellyfin gives no admin rights via LDAP.

**Logout and offboarding must reach every layer.** Testing showed that deactivating someone in
Authentik stops new logins at once, but **not** a Jellyfin session that is already open (R-30).
Offboarding therefore touches every layer the person had:
- Authentik groups and account;
- Jellyfin user and devices;
- Tailscale user and `group:minecraft`;
- the whitelist.

**The host itself.** Testing also showed the opposite mistake: the `home` profile had opened
Proxmox management to every home-network device (INC-02). It's now Tailscale-only, with a
console-only break-glass mode.

## 3. What is left

The remaining trust gaps are accepted, recorded risks rather than unknowns:
- plain HTTP on the home LAN (R-27);
- no MFA for Jellyfin logins (R-29);
- open Jellyfin sessions need the Jellyfin offboarding step (R-30);
- `edge01` is the single trusted header source (R-32);
- every tailnet device of the admin is an admin device (R-21).

TLS and monitoring are the first extensions (chunk 14+).
