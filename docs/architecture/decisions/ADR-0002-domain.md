# ADR-0002 — Internal domain `home.arpa`, real domain kept possible

- Date: 2026-12-05
- Status: accepted; the domain part is superseded by [ADR-0008](ADR-0008-public-domain-and-vps-gateway.md) (`jollyhome.party`, 2026-12-08)

## Context

No public domain is owned. A real domain would allow trusted TLS certificates (Let's Encrypt via
DNS-01) without exposing anything, which phones and OIDC handle better. We may buy one later.

## Decision

- Use `home.arpa` (RFC 8375, reserved for home networks) as the working domain:
  `jellyfin.home.arpa`, `auth.home.arpa`, `admin.home.arpa`, `join.home.arpa`, `map.home.arpa`,
  `mc.home.arpa`.
- The domain is **never hard-coded**: every Compose file, Traefik rule, DNS record and Authentik
  redirect URI takes it from `DOMAIN` in `.env`.
- Minimum scope runs on HTTP inside LAN/tailnet (as the assignment allows). TLS is extension 14+.

## Consequences

- Switching later to e.g. `home.example.com` = change `DOMAIN`, re-create DNS records, update
  Authentik redirect URIs (forward auth) + Jellyfin `JELLYFIN_PublishedServerUrl`, update Tailscale Split DNS. Track this checklist
  in the runbook.
- `home.arpa` cannot get public certificates; TLS on it would need an internal CA.
