# `vps01` — Oracle Cloud ARM VM setup

Decision and rationale: [ADR-0004](../docs/architecture/decisions/ADR-0004-oracle-vm.md).
Do **not** commit the public IP, OCIDs, SSH private keys or Tailscale auth keys.

## 1. Create the instance (OCI console)

| Setting | Value |
|---|---|
| Image | Canonical Ubuntu (latest LTS) **Minimal**, aarch64 — installed: Ubuntu 24.04.5 LTS, kernel 7.0.0-1013-oracle (2026-12-06) |
| Shape | `VM.Standard.A1.Flex` — 1 OCPU, 6 GB RAM |
| Boot volume | 50 GB |
| Networking | new VCN + public subnet, assign a public IPv4 |
| SSH key | upload a **new** public key generated on the Windows PC (`ssh-keygen -t ed25519 -f $HOME\.ssh\vps01`) |
| Hostname | `vps01` |

If you get "Out of capacity" for A1, try another availability domain or retry later.

## 2. Network: OCI security list / NSG

Ingress rules — keep it to exactly one:

| Source | Proto/port | Why |
|---|---|---|
| `<your home public IP>/32` | TCP 22 | SSH from home only |

Remove the default `0.0.0.0/0 → 22` rule once the `/32` rule works. Later, when SSH over Tailscale
works, you can remove even this. Tailscale needs **no** inbound rule (it uses NAT traversal;
optionally UDP 41641 improves direct connections, see chunk 07).

## 3. First login and baseline

```bash
ssh -i ~/.ssh/vps01 ubuntu@<public-ip>
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y unattended-upgrades
sudo dpkg-reconfigure -plow unattended-upgrades
sudo hostnamectl set-hostname vps01
sudo timedatectl set-timezone Europe/Brussels   # adjust
```

SSH hardening (`/etc/ssh/sshd_config.d/10-hardening.conf`):

```text
PasswordAuthentication no
PermitRootLogin no
KbdInteractiveAuthentication no
```

```bash
sudo sshd -t && sudo systemctl reload ssh
```

### Oracle Ubuntu firewall gotcha

Oracle's Ubuntu images ship their own iptables rules in `/etc/iptables/rules.v4` (all inbound is
rejected except SSH). Leave this in place for now. **Do not** run `ufw enable` on top without
reading those rules first, because you can lock yourself out. Record the current state:

```bash
sudo iptables -S
```

## 4. Tailscale (do this in chunk 04, not before)

Install, then join with a tag so the node is owned by the tailnet, not your user:

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --hostname=vps01 --advertise-tags=tag:vps --accept-dns=false
```

- `tag:vps` must exist in `tagOwners` in the policy first.
- No `--advertise-routes`, no `--advertise-exit-node`, no `--ssh`. `--accept-dns=false`: `tag:vps`
  may not reach edge01:53 anyway, and the VM keeps its own resolver.
- Delete the old node (`instance-20260616-1241`) in the console (Machines → … → Remove): it is the
  previous install and still holds admin reach (R-21).
- The policy grants `tag:vps` **nothing** as a source; that is the point (SEC-01 outside variant).

## 5. Verification

| Check | Command | Expected |
|---|---|---|
| Only SSH listening publicly | `sudo ss -tulpn` | `:22` (+ `tailscaled` later) |
| Password login refused | `ssh -o PubkeyAuthentication=no ubuntu@<ip>` | `Permission denied (publickey)` |
| Updates automatic | `systemctl status unattended-upgrades` | active |

## 6. Public Minecraft forward (D-10)

Players connect to the public IP of `vps01` on TCP 25565; `vps01` forwards to `game01:25565`
over Tailscale. Files: [mc-forward/](mc-forward/).

```bash
sudo install -m 0644 mc-forward.nft /etc/mc-forward.nft
sudo install -m 0644 mc-forward.service /etc/systemd/system/
sudo install -m 0644 90-mc-forward.conf /etc/sysctl.d/
sudo sysctl --system && sudo systemctl daemon-reload && sudo systemctl enable --now mc-forward
sudo nft list table inet mcfwd       # counters per rule
```

- Own nft table, not `nftables.service`: Ubuntu's default `/etc/nftables.conf` flushes the whole
  ruleset, Oracle's iptables rules and Tailscale's chains included.
- The forward chain (priority filter - 10, policy drop) runs before Tailscale's `ts-forward`, so
  with `ip_forward = 1` still nothing but 25565 → `game01` is forwarded.
- Per source IP: at most 20 new connections/min and 4 open ones; the rest is dropped or reset.
- `game01` sees every public player as `vps01` (masquerade). Who plays is decided by
  `online-mode` + the enforced whitelist (R-39).
- Also needed: the Tailscale grant `tag:vps → tag:game:25565` (policy in Git, pasted in the
  console) and an OCI ingress rule `0.0.0.0/0`, TCP 25565 (stateful) in the security list.
- Off switch: `sudo systemctl disable --now mc-forward`, or remove the OCI rule.

## 6b. Public web entry (chunk 15.2, ADR-0008)

Visitors reach `join`, `auth` and the bare domain, and behind Authentik forward auth `jellyfin`,
`requests` and `map` (15.3), on `*.jollyhome.party` through the public IP of
`vps01`; HAProxy passes the TLS stream untouched over Tailscale to the `public` Traefik entrypoint
on `edge01:8443` and prepends the visitor's IP (PROXY protocol v2). Files: [public-ingress/](public-ingress/).

```bash
sudo apt-get install -y haproxy                       # 2.8 from Ubuntu 24.04
sudo install -m 0644 haproxy.cfg /etc/haproxy/haproxy.cfg
sudo install -m 0644 public-hosts.lst /etc/haproxy/public-hosts.lst
sudo haproxy -c -f /etc/haproxy/haproxy.cfg && sudo systemctl restart haproxy
# Oracle's iptables (section 3): accept 80/443 before the final REJECT, live and in rules.v4
sudo sed -i '/--dport 22 -j ACCEPT/a -A INPUT -p tcp -m state --state NEW -m multiport --dports 80,443 -m comment --comment "public web entry (HAProxy, chunk 15.2)" -j ACCEPT' /etc/iptables/rules.v4
```

- OCI security list: ingress TCP **destination** port 80 and 443 from `0.0.0.0/0` (stateful).
  Gotcha seen on 2026-12-08: putting the port in *Source Port Range* makes a rule that never matches.
- Tailscale: grant `tag:vps → tag:edge:8443` (only that port); policy tests deny 80/443/53/22 on `edge01`.
- A new public name = a line in `public-hosts.lst` + `public` in its Traefik router's entrypoints +
  a DNS-only record at Cloudflare. All three, or it does not work.
- Off switch: `sudo systemctl stop haproxy` (Minecraft keeps working; it is `mc-forward`).

## 6c. Torrent exit (chunk 15.4, ADR-0008)

qBittorrent on `media01` runs inside gluetun; gluetun's only way out is a WireGuard tunnel to
`vps01` (`wg0`, 10.99.0.1 ↔ 10.99.0.2), and `vps01` SNATs it to the public IP. Not a Tailscale
exit node: nothing else uses the tunnel. Files: [torrent-exit/](torrent-exit/) and the extended
[mc-forward/mc-forward.nft](mc-forward/mc-forward.nft).

```bash
sudo apt-get install -y wireguard-tools
sudo install -d -m 700 /etc/wireguard
sudo sh -c 'umask 077; wg genkey > /etc/wireguard/wg0.key'
sudo sh -c 'wg pubkey < /etc/wireguard/wg0.key'      # goes into media01's wg-torrent.conf
# wg0.conf from torrent-exit/wg0.conf.example with media01's public key, mode 0600
sudo install -m 0644 mc-forward.nft /etc/mc-forward.nft && sudo systemctl restart mc-forward
# Oracle's iptables: UDP 51820 in, and forwarding wg0 <-> enp0s6 (fine filtering is in nft)
sudo iptables -I INPUT 6 -p udp -m udp --dport 51820 -m comment --comment "torrent tunnel (WireGuard, chunk 15.4)" -j ACCEPT
sudo iptables -I FORWARD 2 -i wg0 -o enp0s6 -m comment --comment "torrent tunnel out; filtered in nft inet mcfwd" -j ACCEPT
sudo iptables -I FORWARD 3 -i enp0s6 -o wg0 -m comment --comment "torrent peer port in; filtered in nft inet mcfwd" -j ACCEPT
# ...and the same three lines in /etc/iptables/rules.v4 (before the REJECTs); iptables-restore --test
sudo systemctl enable --now wg-quick@wg0
```

- Oracle's `FORWARD -j REJECT` would otherwise drop the tunnel: unlike Minecraft (out via
  `tailscale0`, accepted by `ts-forward`), `wg0` ↔ `enp0s6` has no Tailscale rule.
- The tunnel may only reach the public internet: `no_tunnel4` blocks the VCN (10/8), the metadata
  service (169.254/16), the tailnet (100.64/10) and other private ranges. `wg0` cannot talk to
  `vps01` itself (iptables INPUT rejects it; nft `input` drops it too).
- Inbound: TCP+UDP 51413 → 10.99.0.2 (qBittorrent's listening port), nothing else.
- OCI security list: ingress UDP 51820, TCP 51413, UDP 51413 from `0.0.0.0/0` (destination port).
- Off switch: `sudo systemctl stop wg-quick@wg0`: qBittorrent then has no internet at all
  (gluetun's kill switch, tested 2026-12-08); Minecraft and the web entry are unaffected.
- Abuse notices for torrent traffic go to Oracle and can cost the whole account (ADR-0008):
  legal content only (R-26, R-37).

## 7. Offboarding

Remove the node from the tailnet admin console, terminate the instance, delete the boot volume,
VCN and the SSH key pair.

## 8. Current state (2026-12-06, updated 2026-12-08)

| Item | State |
|---|---|
| OS | Ubuntu 24.04.5 LTS, aarch64, kernel 7.0.0-1020-oracle, fully upgraded, unattended-upgrades active |
| Tailscale | 1.106.4, `vps01`, `tag:vps`, `--accept-dns=false`; old node `instance-20260616-1241` removed |
| SSH | `10-hardening.conf`: `PermitRootLogin no`, no passwords, `AllowUsers ubuntu`; admin reaches it over Tailscale (`autogroup:admin → tag:vps:22`) |
| Services | rpcbind disabled; public listeners: 22 (sshd), Tailscale; since 2026-12-07 TCP 25565 (forward, section 6); since 2026-12-08 HAProxy 80/443 (6b), WireGuard UDP 51820 and peer port 51413 (6c) |
| Firewall | Oracle iptables defaults (INPUT: established, ICMP, lo, 22, reject rest) + Tailscale's `ts-input`; since 2026-12-07 also nft table `inet mcfwd` (section 6); since 2026-12-08 HAProxy 80/443 (6b) and WireGuard `wg0` UDP 51820 (6c) |
| SEC-01 outside | PASS — no lab port reachable, no lab node visible |

OCI security list ingress now: TCP 22, TCP 25565, TCP 80/443, UDP 51820, TCP/UDP 51413 (sections
2, 6, 6b, 6c). Open point (sweep 2026-12-08): TCP 22 is still open to the internet (key-only);
limit it to the home public IP or close it once Tailscale SSH has proven reliable.
