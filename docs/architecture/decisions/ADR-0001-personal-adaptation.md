# ADR-0001 — Adapt the assignment to personal (home) use

- Date: 2026-12-05
- Status: accepted

## Context

The assignment describes a company (PixelPeak Studios) on a school-provided, nested Proxmox
machine in lab subnet `10.20.0.0/16`. This build runs at home and will actually be used by friends
and family. The available hardware is a laptop with bare-metal Proxmox, a Windows PC on the same
LAN, and an Oracle cloud VM with a public IP.

## Decision

Keep the architecture, security requirements and test IDs of the assignment. Change only what the
environment or audience forces:

| Assignment | This build | Why |
|---|---|---|
| Staff / playtesters / candidates / IT | Family / friends / invited guests / admin | real audience |
| `pp-*` Authentik groups | `hl-*` groups, same semantics | naming only; tests map 1:1 |
| Nested Proxmox, 5 cores / 15 GB / 75 GB | Bare-metal Proxmox on laptop | hardware; assignment budget kept as a self-imposed cap |
| Lab subnet `10.20.0.0/16`, VMs bridged on `vmbr0` | Internal NAT network `10.27.0.0/24` on `vmbr1` | laptop must be portable (ADR-0006) |
| `*.pixelpeak.test` | `*.home.arpa` (pending D-02) | `.test` is fine but `home.arpa` is the standard for home networks |
| "Public" = lab subnet | "Public" = home LAN + guest Wi-Fi; Oracle VM as outside client | no lab |
| — | Oracle VM as a 4th tailnet node (`tag:vps`) | external vantage point for negative tests; later optional real public ingress |
| Teacher-approved versions | Versions pinned and recorded by me | no teacher in the loop |

## Consequences

- Every acceptance test keeps its ID; wording uses the personal roles.
- The Oracle VM is outside the assignment scope. It gets no access by default (deny by omission)
  and is documented as an extension.
- Bare metal means the laptop is a single point of failure (power, lid, Wi-Fi). Proxmox must use
  **Ethernet**: bridging `vmbr0` over Wi-Fi does not work properly.
