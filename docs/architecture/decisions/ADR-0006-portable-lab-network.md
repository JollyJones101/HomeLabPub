# ADR-0006 — Portable lab: internal NAT network on the Proxmox host

- Date: 2026-12-05
- Status: accepted
- Supersedes: [ADR-0005](ADR-0005-static-address-block.md)

## Context

The laptop must stay portable: plug it into any network (home, a friend's place, school) and all
services keep working, both remotely and for people on that network. If the VMs were bridged
straight onto the outer network (`vmbr0`, as in the assignment), every move would change all VM
IPs. That breaks the nftables rules ("only `edge01` may reach this backend"), the DNS records and
the docs. It could also collide with addresses already in use, and it depends on a router we
don't control. At home the router also leaves no free static range (ADR-0005).

## Options

| Option | Result |
|---|---|
| A. VMs on `vmbr0` with DHCP, rely on Tailscale only | VM IPs change per network; firewall rules by IP break; local access depends on the network |
| B. VMs on `vmbr0` with static IPs | collides with whatever network we land on |
| **C. VMs on an internal bridge `vmbr1` with fixed private IPs; the host does NAT** | VM addressing never changes; only the host's outer IP changes |

## Decision

Option **C**.

```text
 any network (home 192.168.0.0/24, school, ...)
        |  DHCP (home: router reservation for convenience)
   [vmbr0]  Proxmox host  ── Tailscale (tag:pve, admin-only)
        |   nftables: masquerade out, DNAT in (home profile)
   [vmbr1]  10.27.0.0/24 — internal "lab network", host = 10.27.0.1 (gateway)
        |-- edge01   10.27.0.21
        |-- media01  10.27.0.22
        '-- game01   10.27.0.23
```

- **Internal lab network** `10.27.0.0/24` on `vmbr1` (no physical port). `vmbr1` plays the role of
  the assignment's lab network; the fixed IPs make every firewall rule and DNS record
  location-independent. We avoid `10.20.0.0/16` because that is the school lab network, so it would
  collide there. We avoid `172.16–31.x` because Docker uses those ranges by default.
- **Outbound:** the host masquerades `10.27.0.0/24` out of whatever interface has the default route.
  This also works over Wi-Fi, because the VMs are routed rather than bridged.
- **Remote access:** Tailscale on each VM, unchanged (outbound-only, works behind any NAT).
- **Local access** (people on the network the laptop is plugged into): the host DNATs its outer IP
  to the VMs. This is the "lab address of `edge01`/`game01`" from the assignment:

  | Outer port on host | → | Internal target |
  |---|---|---|
  | TCP 80 (443 later) | → | `edge01` 10.27.0.21 |
  | UDP/TCP 53 | → | `edge01` 10.27.0.21 |
  | TCP 25565 | → | `game01` 10.27.0.23 |

  Nothing else is forwarded: no 8096, no backend ports, no 22 to VMs.
- **Location profiles:** `home` = DNAT on; `away` = DNAT off. Management is Tailscale-only in both
  (since chunk 13, INC-02; `home-mgmt` = break-glass from the console). Services are not exposed
  on a network we don't trust. Switching is one script that loads the matching nftables
  file (in `proxmox/`).
- **Proxmox host:** `vmbr0` on DHCP. Its hostname maps to the stable `10.27.0.1` in `/etc/hosts`, so
  the Proxmox cluster stack doesn't break when the outer IP changes. Tailscale runs on the host as
  `tag:pve` (a management agent, not an application workload), and only `group:admins` may reach
  22/8006. This is how the UI stays reachable away from home.
- **Home router:** no pool change needed. Optionally add a DHCP reservation for the laptop's MAC so
  the host is always the same address at home.

## Consequences

- **Deviation from the assignment** (§5.2 "connect every VM directly to `vmbr0`, no extra bridge"),
  motivated by portability. `edge01` is still the web trust boundary and still not the gateway;
  the Proxmox host is now the router/NAT for the VMs.
- The host's nftables ruleset is now a security control: it is versioned in Git and tested.
- DNS needs **two views**. Tailnet clients get `edge01`'s Tailscale IP, local clients get the host's
  outer IP (it changes per location, so the record is set by the profile script). This favours
  CoreDNS (`view` plugin) for D-03.
- Backends still only accept `10.27.0.21` (`edge01`). DNAT preserves the client's source IP, so
  Traefik logs show real clients.
- While the laptop is travelling, everything is offline (R-14). Captive-portal or UDP-blocking
  networks may push Tailscale onto DERP relays or block it entirely (R-15).
