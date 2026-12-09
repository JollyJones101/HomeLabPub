# Identity lifecycle (Authentik)

Authentik at `https://auth.jollyhome.party` (`auth01`) is the identity provider for web apps (chunk 10). This page
(the assignment's "enrollment-lifecycle")
describes how a person gets an account, gets access, and loses it. Groups and the enrollment
flow are defined in [auth01/authentik/blueprints/homelab.yaml](../../auth01/authentik/blueprints/homelab.yaml);
people, invitations and passwords are data and never go in Git.

## 1. Three separate access layers

Each layer is granted and revoked on its own. Removing one doesn't remove the others, so
offboarding must touch every layer the person had (IAM-06).

| Layer | Where | Grants |
|---|---|---|
| Network | Tailscale console (user, `group:minecraft`) | reaching `edge01` (web/DNS), and `game01:25565`. Not needed for the browser: `join`, `auth`, `jellyfin`, `requests` and `mc` are public (ADR-0008); needed for the Jellyfin apps, also at home |
| Web identity | Authentik groups `hl-*` | Jellyfin and Seerr (`hl-media`, via LDAP, chunks 11 and 14; from the internet also the Authentik gate, 15.3), map (`hl-map-viewers`, chunk 12), admin app (`hl-admins` + own TOTP device, chunk 12) |
| Game | Minecraft whitelist (`MC_WHITELIST` in `game01/.env`) | joining the world |

## 2. States

```text
 invited ──(uses invitation)──> pending ──(admin approves)──> approved ──(admin)──> deactivated ──> deleted
 (link only)                    hl-pending                    hl-media / hl-players /           is_active = false
                                no access                     hl-map-viewers                    sessions gone
```

| Step | Who | How | Audit event (Authentik → Events) | Access change |
|---|---|---|---|---|
| **Invite** | admin | Directory → Invitations → Create: flow `hl-enrollment`, **single use** on, expiry **≤ 72 h**, name = who it's for. Send the link (`…/if/flow/hl-enrollment/?itoken=…`) privately, one person per link | `model_created` (invitation) | none |
| **Enroll** | invitee | opens the link, picks username + password (≥ 12 chars, zxcvbn ≥ 3) | `invitation_used`, `model_created` (user), `login` | account in `hl-pending` only: no app, no admin API (IAM-05) |
| **Approve** | admin | Directory → Users → user → Groups: add the right `hl-*` group(s), remove `hl-pending`. Players get `hl-players` **and** `hl-map-viewers` (admin, 2026-12-08: players may see the map; two groups, so MAP-02 still holds for `hl-players` alone). Then the other layers: Tailscale invite (and `group:minecraft` for players) if they use the Jellyfin apps or play over Tailscale, whitelist name for players. Family sign in to Jellyfin with their own account, never the local `Admin` (R-40) | `model_updated` (group membership) | the apps of the new group(s) |
| **Change** | admin | add/remove a group | `model_updated` | only that group's apps |
| **Deactivate** | admin | Users → user → **Deactivate** (keeps history), then the user's **Sessions** tab → delete all. Also: **Jellyfin** → disable the user and delete its devices (runbook 11.3); **Seerr** → Users → delete the user (its own Seerr session can otherwise keep working at home / on the tailnet); remove from `group:minecraft` / Tailscale, remove from the whitelist | `model_updated` (is_active) | new Authentik and Jellyfin logins refused at once; Jellyfin from the internet (15.3) needs an Authentik session, so deleting the user's sessions in Authentik (user → **Sessions**) ends it at once, otherwise within 24 h (token lifetime); open Jellyfin sessions on home devices only end with the Jellyfin step (R-30) |
| **Delete** | admin | after a while: delete the user in Authentik and in Jellyfin, remove the Tailscale user | `model_deleted` | none left |

Invitations: the token is used up as soon as the invitation step passes (Authentik deletes a
single-use invitation at that moment, even if the person then abandons the form). If that
happens, create a new one. Expired invitations are refused. Unused ones: delete them.

## 3. Rules

- Never put an invitation link on the join page, in Git, in screenshots or in group chats. The
  join page links to the flow **without** a token (it shows "Invalid invite" on its own).
- One account per person; no shared accounts. The local Jellyfin `Admin` is for setup and
  break-glass only and is signed in on no family device (R-40, done 2026-12-08).
- New accounts always start in `hl-pending`: being invited is not being approved.
- `hl-admins` is for the lab admin app (chunk 12) and needs a TOTP device. Authentik's own admin rights stay with the
  `authentik Admins` group: since 2026-12-06 only the admin's personal account (password + TOTP); the setup account `akadmin` is deactivated. No `hl-*` group is a superuser. Lost TOTP: runbook 10.4.
- Test identities `t-*` (attribute `homelab_test_identity: true`, path `users/homelab`) have no
  password unless a test sets a temporary one, which is revoked afterwards (R-08).

## 4. Test identities (chunk 10)

Deleted by the admin on 2026-12-08 (none left on `auth01`). Before repeating a test that names
one, recreate it in the admin shell with the group below, attribute `homelab_test_identity: true`,
path `users/homelab` and no password (R-08).

| User | Group | Created by |
|---|---|---|
| `t-guest` | `hl-pending` | the real enrollment flow with a single-use invitation (IAM-03) |
| `t-player` | `hl-players` | admin shell |
| `t-family` | `hl-media` | admin shell |
| `t-mapper` | `hl-map-viewers` | admin shell |
| `t-admin` | `hl-admins` | admin shell |

## 5. Jellyfin accounts (chunk 11)

- Jellyfin asks Authentik over LDAP on every login (D-13). Only `hl-media` members are found;
  everyone else gets "invalid username or password".
- Sign in with the Authentik **username**, not the email. Password changes happen in Authentik
  (`auth.jollyhome.party` → user settings), not in Jellyfin.
- The Jellyfin account is created on the first login, without admin rights, with all libraries.
- Jellyfin logins have no MFA (TV apps can't do it, R-29). From the internet (chunk 15.3) the
  Authentik login comes first (`hl-media` only); over Tailscale (or a device using DNS
  `192.168.0.231` at home) Jellyfin's own login only. Apps need Tailscale: on home Wi-Fi without it they
  also take the public path and cannot show the Authentik page.
- The only Jellyfin admin is the local break-glass account from the wizard (runbook 11.4). It is
  not used for watching: every device was moved to a personal account (R-40, admin, 2026-12-08).
- Test identity `t-family` was created in Jellyfin by the chunk 11 tests; the Authentik user is
  gone since 2026-12-08, so it can no longer log in (delete it in Jellyfin too, or recreate both).
