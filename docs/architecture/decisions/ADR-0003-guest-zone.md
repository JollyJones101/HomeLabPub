# ADR-0003 — No guest Wi-Fi; Guest zone is simulated

- Date: 2026-12-05
- Status: accepted

## Context

The router has a guest Wi-Fi, but it will not be used for this project. The assignment still
requires a Guest zone and test `SEC-01` ("Guest reaches no internal or management zone").

## Decision

"Guest" = an **untrusted device that is not an admin**. It is represented by two test clients:

1. **Outside guest:** the Oracle VM (`vps01`, `tag:vps`) — on the tailnet but granted nothing.
2. **Inside guest:** a device on the home LAN that is not in `group:admins` (e.g. a phone or a
   separate Windows user/browser profile), tested against management ports (22, 8006, Authentik
   admin, Traefik dashboard) and backend ports.

## Consequences

- On the home LAN there is no network-level isolation of guests: protection relies on host
  firewalls (nftables on each VM, Proxmox firewall on the host) and Authentik. This is recorded as
  residual risk R-12.
- `SEC-01` is executed twice (outside + inside) and both results are recorded.
