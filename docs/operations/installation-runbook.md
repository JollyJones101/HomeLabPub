# Installation runbook

Reproducible steps, in build order. Commands marked **PVE** run in the Proxmox shell (web UI →
node → **>_ Shell**, or SSH). Commands marked **PC** run in PowerShell on the Windows PC.

---

## Chunk 01 — Proxmox host baseline

### Part A — safe baseline (no network changes)

Keep the laptop's own screen and keyboard available in case something goes wrong.

#### A1. Repositories and updates

Proxmox 9 is based on Debian 13 (trixie). Without a subscription, use the no-subscription repo.
The UI is the least error-prone way:

1. Web UI → node → **Updates → Repositories**
2. **Add** → `No-Subscription` → Add
3. Select `pve-enterprise` → **Disable**; do the same for the `ceph` enterprise entry
4. Then:

```bash
# PVE
apt update && apt full-upgrade -y
reboot
```

Check: **Updates → Repositories** shows no warnings except "no subscription".

#### A2. Laptop power behaviour

The host must keep running with the lid closed and must never sleep.

```bash
# PVE
mkdir -p /etc/systemd/logind.conf.d
cat > /etc/systemd/logind.conf.d/10-lid.conf <<'EOF'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
EOF
systemctl restart systemd-logind
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
```

Check: close the lid, wait one minute, and the web UI from the PC still responds.

#### A3. SSH key for the admin (Windows PC)

```powershell
# PC
ssh-keygen -t ed25519 -f $HOME\.ssh\pve -C "admin@pve"
type $HOME\.ssh\pve.pub | ssh root@<host-ip> "cat >> /root/.ssh/authorized_keys"
ssh -i $HOME\.ssh\pve root@<host-ip> hostname
```

On Proxmox `/root/.ssh/authorized_keys` is a link to `/etc/pve/priv/authorized_keys`; appending is fine.

Only once the key login works, turn off password logins over SSH (the web UI login is separate):

```bash
# PVE
cat > /etc/ssh/sshd_config.d/10-hardening.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
EOF
sshd -t && systemctl reload ssh
```

Check from the PC: `ssh -o PubkeyAuthentication=no root@<host-ip>` → `Permission denied (publickey)`.

Optional, recommended: web UI → Datacenter → Permissions → Two Factor → add TOTP for `root@pam`.
Never store the seed or QR code in the repo.

#### A4. Inventory (input for part B)

```bash
# PVE
hostname -f
ip -br link
ip -br addr
ip route
cat /etc/network/interfaces
cat /etc/hosts
lsblk -o NAME,SIZE,TYPE,ROTA,MOUNTPOINT
pvesm status
free -h
ss -tulpn
```

Store the trimmed output in [proxmox/vm-inventory.md](../../proxmox/vm-inventory.md) (host section).
Redact public IPs.

**Part A done when:** updates applied, lid closed without sleep, SSH key-only works, inventory
recorded.

### Part B — portable networking (ADR-0006)

**Do this at the laptop's own screen and keyboard.** Steps B3 and B5 can cut off the web UI and
SSH; the local console always keeps working. Finish part A first.

Files used (copy them over with `scp` or paste them in with `nano`):

| Repo file | Destination on host |
|---|---|
| [proxmox/network/interfaces](../../proxmox/network/interfaces) | `/etc/network/interfaces` |
| [proxmox/nftables/homelab.nft](../../proxmox/nftables/homelab.nft) | `/etc/homelab/homelab.nft` |
| [proxmox/nftables/nftables.conf](../../proxmox/nftables/nftables.conf) | `/etc/nftables.conf` |
| [scripts/pve-profile.sh](../../scripts/pve-profile.sh) | `/usr/local/sbin/pve-profile` (mode 755) |

From the PC, inside the repo folder:

```powershell
# PC
scp -i $HOME\.ssh\pve proxmox/network/interfaces proxmox/nftables/homelab.nft proxmox/nftables/nftables.conf scripts/pve-profile.sh root@192.168.0.231:/root/
```

#### B1. Preparation

```bash
# PVE
cp /etc/network/interfaces /root/interfaces.bak
cp /etc/hosts /root/hosts.bak
command -v dhclient || command -v dhcpcd || echo "NO DHCP CLIENT"
```

If it prints `NO DHCP CLIENT`: `apt install isc-dhcp-client` before continuing. Without one,
`vmbr0` gets no address in B3.

Optional: in the home router, add a DHCP reservation for MAC `<nic-mac>` (`nic0`/`vmbr0`)
so the host always gets the same address at home.

#### B2. Disable unused services

```bash
# PVE
systemctl disable --now rpcbind.socket rpcbind.service
```

Check: `ss -tulpn | grep 111` returns nothing.

#### B3. Network: DHCP outside, internal bridge inside

```bash
# PVE
install -m 644 /root/interfaces /etc/network/interfaces
sed -i 's/^192\.168\.0\.231\s\+pve\.home\.arpa\s\+pve$/10.27.0.1 pve.home.arpa pve/' /etc/hosts
grep pve /etc/hosts        # expect: 10.27.0.1 pve.home.arpa pve
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-homelab-forward.conf
sysctl --system | grep ip_forward
ifreload -a
ip -br addr                # vmbr0: new DHCP address; vmbr1: 10.27.0.1/24
ip route                   # default via 192.168.0.1 dev vmbr0
```

The hostname now points to the stable `10.27.0.1`, so the Proxmox cluster service never breaks
when the outer address changes. The web UI is now at `https://<new vmbr0 address>:8006`.

If something is wrong, roll back from the console:
`cp /root/interfaces.bak /etc/network/interfaces && cp /root/hosts.bak /etc/hosts && ifreload -a`.

#### B4. Tailscale on the host

First, in the Tailscale admin console → **Access controls**, add a tag owner to the policy (keep
the rest as is for now; the real policy follows in chunk 04):

```json
"tagOwners": {
    "tag:pve": ["autogroup:admin"]
}
```

Then install from Tailscale's apt repository (Proxmox 9 = Debian trixie):

```bash
# PVE
curl -fsSL https://pkgs.tailscale.com/stable/debian/trixie.noarmor.gpg -o /usr/share/keyrings/tailscale-archive-keyring.gpg
curl -fsSL https://pkgs.tailscale.com/stable/debian/trixie.tailscale-keyring.list -o /etc/apt/sources.list.d/tailscale.list
apt update && apt install -y tailscale
tailscale up --hostname=pve --advertise-tags=tag:pve --accept-dns=false
tailscale ip -4
```

- `tailscale up` prints a login URL: open it, log in. Never paste that URL in the repo or chat logs.
- `--accept-dns=false`: the host keeps DNS from DHCP. MagicDNS would fight over `/etc/resolv.conf`.
- No `--advertise-routes`, no `--advertise-exit-node` (assignment: no subnet router).

Check from the PC (Tailscale running there): `https://<pve tailscale ip>:8006` opens the web UI.

#### B5. Firewall + NAT

```bash
# PVE
mkdir -p /etc/homelab
install -m 644 /root/homelab.nft /etc/homelab/homelab.nft
install -m 644 /root/nftables.conf /etc/nftables.conf
install -m 755 /root/pve-profile.sh /usr/local/sbin/pve-profile
nft -c -f /etc/nftables.conf && echo "syntax ok"
nft -f /etc/nftables.conf && pve-profile home
systemctl enable nftables
pve-profile status
```

The ruleset loads in the `away` profile. Since chunk 13 (INC-02) management is Tailscale-only in
every profile; from the laptop console `pve-profile home-mgmt` opens it on `vmbr0` temporarily
(break-glass). If you get locked out anyway, from the console: `nft delete table inet homelab`.

Checks:

| Check | How | Expected |
|---|---|---|
| UI over LAN (home) | PC → `https://<vmbr0 ip>:8006` | times out (only `home-mgmt` opens it) |
| UI over Tailscale | PC → `https://<tailscale ip>:8006` | opens |
| Spice/rpcbind closed | PC: `Test-NetConnection <vmbr0 ip> -Port 3128` | `TcpTestSucceeded : False` |
| Away blocks LAN | `pve-profile away`, then the LAN UI | times out; Tailscale UI still opens |
| Back home | `pve-profile home` | LAN services (80/53/25565) again; LAN UI stays closed |

#### B6. Reboot test

```bash
# PVE
reboot
```

After boot (from the console or over Tailscale):

```bash
# PVE
ip -br addr; pve-profile status; tailscale status
```

Expected: `vmbr0` has a DHCP address, `vmbr1` is `10.27.0.1/24`, profile **away**, Tailscale
connected. Run `pve-profile home` (over Tailscale) to bring the LAN services back.

The test "a VM on `vmbr1` reaches the internet" runs at the start of chunk 02, with the first VM.

**Part B done when:** all checks above pass and the listener inventory is updated
(`ss -tulpn`, expect 22 / 8006 / 3128 still listening but only reachable as the firewall allows).

#### Doing part B remotely (how it was actually done, 2026-12-05)

Part B was executed over SSH from the Windows PC instead of at the console, in this order:
B1 → B2 → **B4 (Tailscale) before B3** → B3 → B5 → B6. With Tailscale first, the host keeps a
stable `100.x` address while its LAN address changes, so SSH never has to find the new IP.

Each risky step had a **dead-man switch**: an undo scheduled with `systemd-run` that runs unless
it is cancelled after verification.

```bash
# B3: arm undo (5 min), then apply detached so a dropped SSH session can't interrupt it
systemd-run --on-active=300 --unit=homelab-net-rollback /root/pve-net-rollback.sh
systemd-run --unit=homelab-net-apply /root/pve-net-apply.sh
# ...verify over Tailscale, then:
systemctl stop homelab-net-rollback.timer

# B5: same idea for the firewall
systemd-run --on-active=300 --unit=homelab-fw-rollback nft delete table inet homelab
nft -f /etc/nftables.conf && pve-profile home
# ...verify, then:
systemctl stop homelab-fw-rollback.timer
```

Scripts: [scripts/pve-net-apply.sh](../../scripts/pve-net-apply.sh),
[scripts/pve-net-rollback.sh](../../scripts/pve-net-rollback.sh).

Lessons:
- `tailscale up --advertise-tags=tag:pve` fails with "requested tags are invalid or not
  permitted" until `tagOwners` for that tag is saved in the policy.
- Don't use `pkill -f '<text>'` inside an `ssh "..."` command when the same text is in that
  command line: it matches and kills its own SSH session.

#### Notes (part B)

- Do not enable the Proxmox built-in firewall (Datacenter → Firewall) on top of this; the
  host is protected by `inet homelab` only (one place to reason about).
- Editing networking in the Proxmox web UI rewrites `/etc/network/interfaces`; diff against Git after.
- Wi-Fi as uplink (`wlo1`) is not set up. It would need `wpa_supplicant` and `WAN` changed in
  `homelab.nft` and `pve-profile`. Future option.

---

## Chunk 02 — Debian template + three VMs

### 02.1 Download and verify the cloud image

```bash
# PVE
mkdir -p /root/images && cd /root/images
B=https://cloud.debian.org/images/cloud/trixie/latest
curl -fsSLO $B/SHA512SUMS
curl -fsSLO $B/debian-13-genericcloud-amd64.qcow2
grep ' debian-13-genericcloud-amd64.qcow2$' SHA512SUMS | sha512sum -c -   # must say OK
```

`genericcloud` = small image without hardware drivers that VMs don't need.

### 02.2 Cloud-init template (VMID 9000)

The admin public key must have **LF** line endings. A `.pub` copied from Windows ends in CRLF,
and the stray `\r` ends up in `authorized_keys`. Strip it first.

```bash
# PVE  (admin.pub = the PC's ~/.ssh/pve.pub, copied with scp)
sed -i 's/\r$//' /root/admin.pub
qm create 9000 --name debian13-tpl --ostype l26 --cpu host --cores 1 --memory 1024 --balloon 0 \
  --net0 virtio,bridge=vmbr1 --scsihw virtio-scsi-single \
  --scsi0 local-lvm:0,import-from=/root/images/debian-13-genericcloud-amd64.qcow2,iothread=1,discard=on \
  --ide2 local-lvm:cloudinit --boot order=scsi0 --serial0 socket --vga serial0 --agent enabled=1 \
  --ciuser labadmin --sshkeys /root/admin.pub --nameserver '9.9.9.9 1.1.1.1' \
  --searchdomain home.arpa --ciupgrade 1
qm template 9000
qm config 9000 | grep sshkeys     # must end in %0A, not %0D%0A
```

Choices:
- `cpu host`: best performance; live migration is irrelevant on one node.
- Balloon off: fixed RAM, no surprises (R-13).
- VirtIO SCSI single + `iothread` + `discard`: the best Proxmox can do on the HDD (ADR-0007).
- Serial console: the cloud image has no graphical console.
- No password: cloud-init without `cipassword` leaves only key login.

### 02.3 Clone the VMs

[scripts/pve-create-vms.sh](../../scripts/pve-create-vms.sh) makes full clones (independent of
the template) with VMID `1xx` ↔ IP `10.27.0.xx`:

```bash
# PVE
bash /root/pve-create-vms.sh
for id in 121 122 123; do qm start $id; done
```

First boot takes about 2 minutes on the HDD (cloud-init + package upgrade).

### 02.4 Reaching the VMs from the PC

The VMs live on `10.27.0.0/24`, which the PC cannot route to. Jump through the host. Example
`~/.ssh/config` on the PC (not created automatically):

```text
Host pve
    HostName <ts-pve>
    User root
    IdentityFile ~/.ssh/pve

Host edge01 media01 game01
    User labadmin
    IdentityFile ~/.ssh/pve
    ProxyJump pve

Host edge01
    HostName 10.27.0.21
Host media01
    HostName 10.27.0.22
Host game01
    HostName 10.27.0.23
```

Then: `ssh edge01`. In chunk 04 the VMs get their own Tailscale addresses.

### 02.5 Checks (per VM)

| Check | Command | Expected |
|---|---|---|
| Identity | `hostname -f` | `edge01.home.arpa` etc. |
| Admin + sudo | `id; sudo -n true` | `labadmin` in `sudo`, no password prompt |
| NAT internet | `ping -c1 9.9.9.9; curl -I https://deb.debian.org` | reply, HTTP 200 |
| DNS | `resolvectl dns` | `9.9.9.9 1.1.1.1` |
| Time | `timedatectl show -p NTPSynchronized` | `yes` |
| SSH policy | `sudo sshd -T \| grep -E 'passwordauth\|permitroot'` | `no` / `without-password` |
| Updates | `apt list --upgradable` | nothing |
| Listeners | `sudo ss -tulpn` | 22, resolved stub on localhost, LLMNR 5355 (removed in chunk 03) |

**Chunk 02 done when:** all checks pass on all three VMs and PVE-01 / MGT-01 are recorded.

---

## Chunk 03 — VM hardening + Docker baseline

Everything is in [scripts/vm-baseline.sh](../../scripts/vm-baseline.sh) plus the files in
[vm-baseline/](../../vm-baseline/). The script is idempotent and runs as root on each VM.

```bash
# PC (Git Bash), per VM, through the pve jump host
tar -cf - vm-baseline scripts/vm-baseline.sh | ssh -J root@<pve-ts-ip> labadmin@10.27.0.21 \
  "rm -rf /tmp/vm-baseline /tmp/scripts; tar -C /tmp -xf - && mv /tmp/scripts/vm-baseline.sh /tmp/ && sudo bash /tmp/vm-baseline.sh"
# verify (table below), then cancel the safety rollback:
ssh -J root@<pve-ts-ip> labadmin@10.27.0.21 sudo systemctl stop vm-baseline-rollback.timer
```

What it does:

| Step | Change | Why |
|---|---|---|
| Packages | `qemu-guest-agent`, `unattended-upgrades` (daily), `nftables`, tz `Europe/Brussels` | clean shutdowns/IP reporting in Proxmox; security updates; firewall |
| Resolver | LLMNR + mDNS off (`resolved.conf.d/10-homelab.conf`) | removes port 5355 listening on all interfaces |
| Safety | `systemd-run --on-active=300` rollback of SSH hardening + firewall | no console needed if access breaks |
| SSH | `PermitRootLogin no`, no passwords, `AllowGroups sshadmins` (only `labadmin`) | only the admin role may log in (assignment §6.1) |
| Firewall | `table inet vmfw`: input drop; SSH only from `10.27.0.1` (jump host) and `tailscale0`; ICMP; Tailscale UDP 41641; per-VM `services` chain | deny by omission; no lateral SSH between VMs |
| Docker | Docker CE + Compose v2 from Docker's apt repo (`docker.sources`, signed); `daemon.json`: log rotation 10 MB × 3, `live-restore` | reproducible, official packages; logs can't fill the HDD |

Firewall and Docker side by side:
- `vmfw` only filters INPUT. Docker-published ports are DNATed to containers and pass FORWARD,
  so they are **not** blocked by `vmfw`. Restricting them ("only `edge01` may reach this
  backend") happens in Docker's `DOCKER-USER` chain from chunk 08 on.
- Don't run `systemctl restart nftables`: its stop step flushes the whole ruleset, including
  Docker's. Reload with `sudo nft -f /etc/nftables.conf`.
- Service ports per VM go in `/etc/homelab/services.d/NN-name.nft`, e.g.
  `add rule inet vmfw services tcp dport 25565 accept`.

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | new SSH session as `labadmin` | works, member of `sshadmins` |
| 2 | `ssh root@<vm>` | `Permission denied (publickey)` |
| 3 | temporary user with a **valid key** but not in `sshadmins` | `Permission denied` (then delete the user) |
| 4 | from another VM: TCP 22 | blocked (timeout) |
| 5 | ping from another VM | ok |
| 6 | `sudo ss -tulpn` | only 22 + resolver stub on localhost |
| 7 | `sudo docker run --rm hello-world`; `docker compose version` | "Hello from Docker", Compose v2 |
| 8 | SSH with `-o PubkeyAuthentication=no` | `Permission denied (publickey)` (no password prompt) |
| 9 | reboot VM | `inet vmfw` + Docker tables loaded, Docker active, internet ok |

## Chunk 05 — Internal DNS + Split DNS

CoreDNS runs on `edge01` from [edge01/compose.yml](../../edge01/compose.yml) with the config in
[edge01/dns/](../../edge01/dns/). It answers `home.arpa` with a different "view" per client
source, and forwards everything else to 9.9.9.9 / 1.1.1.1.

| View | Client source | Zone file | Answers |
|---|---|---|---|
| tailnet | `100.64.0.0/10` | `tailnet.zone` | Tailscale IPs (web → edge01, `mc` → game01) |
| lab | `10.27.0.0/24` (the VMs) | `lab.zone` | `10.27.0.x` over vmbr1 |
| local | anything else (arrives through the host DNAT, `home` profile only) | `local.zone` | host outer IP `192.168.0.231` |

Design choices:
- **Host networking**: CoreDNS must see the real client IP to pick a view, and with host networking
  the VM firewall (`inet vmfw` INPUT) applies, unlike Docker-published ports. It binds only to
  `10.27.0.21` and the Tailscale IP, because systemd-resolved already holds `127.0.0.53:53`.
- **`file` zones, not `hosts`**: the `hosts` plugin has no SOA and answers unknown names with
  SERVFAIL. Authoritative zones give NXDOMAIN (unknown name) and NODATA (e.g. no AAAA).
  **Bump the SOA serial** on every change; CoreDNS reloads the zone within a minute.
- Container: pinned `coredns/coredns:1.15.0`, read-only, all capabilities dropped except
  `NET_BIND_SERVICE`, `no-new-privileges`, 0.25 CPU / 128 MB.

### 05.1 Deploy on edge01

```bash
# PC (Git Bash), from the repo root
tar -cf - -C edge01 compose.yml dns | ssh labadmin@<ts-edge01> \
  'sudo mkdir -p /opt/homelab/edge01 && cd /opt/homelab/edge01 && sudo tar -xf - --no-same-owner'
ssh labadmin@<ts-edge01> 'sudo install -m 0644 /opt/homelab/edge01/dns/10-dns.nft /etc/homelab/services.d/ \
  && sudo nft -f /etc/nftables.conf && cd /opt/homelab/edge01 && sudo docker compose up -d'
```

`10-dns.nft` opens UDP/TCP 53 in the `services` chain. `edge01` is only reachable from vmbr1 and
`tailscale0`, so this does not expose DNS anywhere else.

### 05.2 VMs use edge01 for home.arpa only

[vm-baseline/resolved-20-home-arpa.conf](../../vm-baseline/resolved-20-home-arpa.conf) →
`/etc/systemd/resolved.conf.d/20-home-arpa.conf` on every VM (`DNS=10.27.0.21`,
`Domains=~home.arpa`), then `sudo systemctl restart systemd-resolved`.

### 05.3 Tailscale Split DNS (admin, console)

Console → **DNS** → Nameservers → **Add nameserver → Custom** → `<ts-edge01>`, enable
**Restrict to domain** → `home.arpa`. The policy already allows `autogroup:member → tag:edge:53`.
Lab nodes keep `--accept-dns=false`, so this only affects user devices.

### 05.4 Local clients (home network)

With the `home` profile the host DNATs UDP/TCP 53 to `edge01`. A device at home either sets its
DNS to `192.168.0.231` (per device), or the router hands it out. `local.zone` hardcodes
`192.168.0.231`: give the laptop a **DHCP reservation** in the router (MAC `<nic-mac>`).
On another network, edit `local.zone` (and the serial) or use the tailnet names instead.

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | VM: `resolvectl query auth.home.arpa` / `mc.home.arpa` | `10.27.0.21` / `10.27.0.23` |
| 2 | VM: `resolvectl query deb.debian.org` | resolves (via 9.9.9.9) |
| 3 | PC: `Resolve-DnsName jellyfin.home.arpa -Server <ts-edge01>` | `<ts-edge01>`; `mc` → `<ts-game01>` |
| 4 | PC: `Resolve-DnsName jellyfin.home.arpa -Server 192.168.0.231` (`home` profile) | `192.168.0.231` |
| 5 | any view: `nope.home.arpa` | NXDOMAIN ("does not exist"), not SERVFAIL |
| 6 | PC after Split DNS: `Resolve-DnsName mc.home.arpa` (no `-Server`) | `<ts-game01>` |
| 7 | `sudo ss -tulpn` on edge01 | 53 only on `10.27.0.21`, the Tailscale IP and the 127.0.0.53/54 stub |

## Chunk 06 — Minecraft on game01

[game01/compose.yml](../../game01/compose.yml): `itzg/minecraft-server:2026.11.1-java25`, vanilla
Minecraft `26.3` (D-08), named volume `mc-data`.

| Setting | Value | Why |
|---|---|---|
| Networking | host, port 25565 | `inet vmfw` decides who connects (Docker-published ports would bypass it, R-20); no dependency on the Tailscale IP at boot |
| Firewall | `services.d/20-minecraft.nft`: TCP 25565 | reachable via vmbr1 (host DNAT for local players, VMs) and `tailscale0` (policy: `group:minecraft` only) |
| Process | UID/GID `25565`, all capabilities dropped, `no-new-privileges` | UID 1000 is `labadmin` (passwordless sudo) on the VM; 25565 has no account |
| Memory | heap 1792M (Xms = Xmx, Aikar flags), container limit 2.5G, 1.8 CPU | 2G heap left only ~0.2G headroom → OOM-kill risk mid-save |
| Game | max 5 players, view 8 / simulation 6, `online-mode=true`, whitelist on + enforced | small group, weak CPU/HDD, only real accounts, only invited names |
| Admin | RCON + query off; console pipe (`mc-send-to-console`) instead | no admin port to protect |
| Stop | `stop_grace_period: 60s` | the world is saved before the container stops |

### 06.1 Deploy

```bash
# PC (Git Bash), from game01/
tar -cf - compose.yml minecraft/20-minecraft.nft | ssh labadmin@<ts-game01> \
  'sudo mkdir -p /opt/homelab/game01 && cd /opt/homelab/game01 && sudo tar -xf - --no-same-owner'
# on game01: create .env from .env.example (chmod 600), then
sudo install -m 0644 minecraft/20-minecraft.nft /etc/homelab/services.d/ && sudo nft -f /etc/nftables.conf
sudo docker compose up -d
# first time only, when switching the UID of an existing volume:
#   sudo docker compose down && sudo chown -R 25565:25565 /var/lib/docker/volumes/game01_mc-data/_data
```

### 06.2 Players (admin)

1. Tailscale console → Access controls → add the player's login to `group:minecraft`
   (membership is kept in the console, not in Git).
2. Whitelist: put the Java username in `MC_WHITELIST` in `/opt/homelab/game01/.env` and run
   `sudo docker compose up -d`, or at runtime:
   `sudo docker compose exec minecraft mc-send-to-console whitelist add <name>`.
3. The player connects to `mc.home.arpa` (Split DNS) or `<ts-game01>`; at home, to
   `192.168.0.231` (`home` profile).

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | Server list ping to `192.168.0.231:25565` (home profile) | version 26.3, 0/5 players, MOTD |
| 2 | TCP 25575 via LAN and tailnet | closed/timeout; `enable-rcon=false` in `server.properties` |
| 3 | TCP 25565 via tailnet from a device **not** in `group:minecraft` | timeout (Tailscale policy) |
| 4 | `ss -tulpn` on game01 | `*:25565` java, plus 22 / Tailscale / resolver stub |
| 5 | `docker compose down && up -d` | log has no "No existing world data", world kept |
| 6 | `ps -eo uid,comm` | java runs as `25565` |
| 7 | whitelisted player in `group:minecraft` joins (`MC-01`, `VPN-02`); non-whitelisted is refused | admin, with a real client |

## Chunk 08 — Traefik + join page + backend isolation

| Part | Where | Key points |
|---|---|---|
| Traefik `v3.8.0` | `edge01`, [edge01/traefik/](../../edge01/traefik/) | host networking, `:80`; static `traefik.yml` vs. dynamic `dynamic/*.yml` (file provider, live reload); no Docker provider (no socket); dashboard **off** until Authentik (chunk 10); ping only on `127.0.0.1:8082`; `aliasHeadersStrategy: delete` |
| Access log | Traefik stdout (JSON, Docker log rotation) | `RequestPath` and all headers dropped: query strings can hold secrets (`api_key=`) |
| Headers | `security-headers@file` on the whole entrypoint | nosniff, `X-Frame-Options: DENY`, referrer + permissions policy, `Server`/`X-Powered-By` removed; strict CSP (`csp-static`) on the join page |
| Join page | `media01`, [media01/join-page/](../../media01/join-page/) | own HTML/CSS, `nginx-unprivileged:1.31.7-alpine`, read-only, UID 25080, 64 MB, published on `10.27.0.22:8080` only |
| Backend isolation | `media01`, `services.d/30-backend-guard.nft` | chain `backend_guard`, hook forward, priority `filter - 10` (before Docker): DNATed **new** connections from `eth0`/`tailscale0` are dropped unless the source is `10.27.0.21` |

Why not `DOCKER-USER`: it is an iptables chain that Docker owns; rules there need a separate
persistence mechanism and are easy to lose. A base chain in our own `inet vmfw` table is loaded by
`nftables.service` at boot, survives Docker restarts, and its drop is final for the packet.
It also covers every future backend on `media01` (Jellyfin, Authentik) without per-port rules.

Routes use `{{ env "DOMAIN" }}` from `.env`, so a real domain later is a one-line change.

### 08.1 Deploy

```bash
# edge01 (from the repo: tar -cf - -C edge01 compose.yml traefik | ssh ... 'cd /opt/homelab/edge01 && sudo tar -xf -')
sudo install -m 0644 traefik/20-web.nft /etc/homelab/services.d/ && sudo nft -f /etc/nftables.conf
sudo docker compose up -d
# media01 (tar -cf - -C media01 compose.yml join-page | ...)
sudo install -m 0644 join-page/30-backend-guard.nft /etc/homelab/services.d/ && sudo nft -f /etc/nftables.conf
sudo docker compose up -d
```

New route = new file in `edge01/traefik/dynamic/`, copied to the VM; Traefik picks it up without a
restart. `traefik.yml` changes need `sudo docker compose restart traefik`.

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | PC (tailnet): `curl http://join.home.arpa/` | 200, served via `<ts-edge01>` |
| 2 | PC (LAN, `home` profile): `curl --resolve join.home.arpa:80:192.168.0.231 http://join.home.arpa/` | 200 |
| 3 | response headers | CSP, nosniff, `X-Frame-Options: DENY`, no `Server` |
| 4 | unknown `Host`, `/dashboard/`, `/api/rawdata` | 404 |
| 5 | `edge01:8080`, `edge01:8082` from the PC | no connection |
| 6 | `10.27.0.22:8080` from `edge01` / `game01` / `pve` | 200 / blocked / blocked; `backend_guard` counter rises |
| 7 | `<ts-media01>:8080` from the PC | no connection |
| 8 | reboot `media01` | guard loaded, join healthy, check 6 unchanged |
| 9 | access log | no request path, no headers |

## Media storage (chunk 09 preparation, D-11)

A separate data disk keeps the media library apart from the system disk: a full library cannot
fill `/`, and the disk is left out of Proxmox backups (`backup=0`, media is replaceable and big).

```bash
# pve: hot-add a 300 GB thin disk to media01 (no reboot needed)
qm set 122 --scsi1 local-lvm:300,iothread=1,discard=on,backup=0,serial=media01-data
# media01: the disk shows up as /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1 (serial media01-data)
sudo mkfs.ext4 -L media -m 0 /dev/sdb          # check serial + size with lsblk first!
echo "UUID=<uuid> /srv/media ext4 defaults,noatime,nofail,x-systemd.device-timeout=10s 0 2" | sudo tee -a /etc/fstab
sudo mount /srv/media
sudo groupadd -g 2000 media && sudo usermod -aG media labadmin
sudo mkdir -p /srv/media/{library/{movies,shows},downloads,uploads}
sudo chown -R root:media /srv/media && sudo chmod -R 2775 /srv/media
```

| Folder | Use |
|---|---|
| `library/movies`, `library/shows` | what Jellyfin shows (chunk 09) |
| `downloads/` | reserved for future download tooling (R-26) |
| `uploads/` | drop zone: copy files from the PC with WinSCP/SFTP over Tailscale (`labadmin@<ts-media01>`), then move them into `library/` |

- One filesystem for all folders, so moving a finished download into `library/` is instant and
  hardlinks work.
- Group `media` (GID 2000) with setgid folders: containers run as their own UID with group 2000.
- `nofail`: if the disk is missing, media01 still boots (Jellyfin then shows an empty library).
- Grow later: `qm resize 122 scsi1 +200G` on pve, then `sudo resize2fs /dev/sdb` on media01.

Checks: `findmnt /srv/media` after a reboot → `rw,noatime`; `labadmin` can write to `uploads/`.

## Chunk 09 — Jellyfin behind Traefik

| Part | Setting | Why |
|---|---|---|
| Image | `jellyfin/jellyfin:12.4.20261026-211555` (12.4.0) | exact build pinned |
| User | `25096:2000` (group `media`) | no VM account (R-22); reads and writes `/srv/media` (D-11) |
| Port | `10.27.0.22:8096` only | `backend_guard`: only `edge01` gets through (PRX-02); no discovery ports |
| Volumes | `jf-config`, `jf-cache` (named, chowned to 25096), `/srv/media` → `/media` | config apart from the media disk |
| Limits | 1.5 CPU, 2 GiB; no hardware transcoding | the laptop GPU is not passed through; prefer direct play |
| `network.xml` | [media01/jellyfin/network.xml](../../media01/jellyfin/network.xml): `KnownProxies=10.27.0.21`, no auto-discovery, no UPnP | real client IPs from Traefik's `X-Forwarded-For`; nothing announces itself |
| Route | [edge01/traefik/dynamic/jellyfin.yml](../../edge01/traefik/dynamic/jellyfin.yml) | WebSockets work by default; health check `/health` |

**Setup phase:** whoever finishes the first-run wizard becomes the Jellyfin admin. Until the admin
has done it, the route carries `setup-admin-only` (an IP allow-list with the admin PC's Tailscale
IP); everyone else gets 403.

### 09.1 Deploy

```bash
# media01: create volumes first, hand them to the Jellyfin UID, then start
sudo docker compose create jellyfin
for v in jf-config jf-cache; do sudo chown 25096:2000 /var/lib/docker/volumes/media01_$v/_data; done
sudo docker compose up -d jellyfin
# network.xml (stop, copy into the volume, start)
sudo docker compose stop jellyfin
sudo install -o 25096 -g 2000 -m 0644 jellyfin/network.xml /var/lib/docker/volumes/media01_jf-config/_data/config/
sudo docker compose start jellyfin
# edge01: copy traefik/dynamic/jellyfin.yml; Traefik loads it without a restart
```

### 09.2 Wizard (admin, from the PC)

1. Open `http://jellyfin.home.arpa`, choose a language, create the admin account (strong password,
   kept in your password manager, never in Git).
2. Libraries: **Movies** → `/media/library/movies`, **Shows** → `/media/library/shows`.
3. Remote access: leave **allowed** (all clients arrive through Traefik); leave automatic port
   mapping off.
4. Afterwards: remove `setup-admin-only` from the router in `jellyfin.yml` (or ask Claude).
5. Add a short test file to `/srv/media/uploads/` (WinSCP), move it into `library/movies/`, scan
   the library, and play it in the browser: Dashboard → Activity should show **Direct Play**.

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | `docker inspect` health; `ps -eo uid,gid,comm` | healthy; `25096 2000 jellyfin` |
| 2 | PC: `curl http://jellyfin.home.arpa/health` | `Healthy` |
| 3 | During setup: LAN path `--resolve jellyfin.home.arpa:80:192.168.0.231` | 403 |
| 4 | 8096 from PC (tailnet/LAN), `game01`, `pve`, `vps01` | no connection; from `edge01`: 200 |
| 5 | `/System/Info/Public` | `StartupWizardCompleted: true` after the wizard |
| 6 | play a file through `jellyfin.home.arpa` | Direct Play, no transcoding |

## Chunk 10 — Authentik

Authentik `2026.11.0` (server + worker) with PostgreSQL `16.11-alpine` on `media01`
([media01/compose.yml](../../media01/compose.yml)), route `auth.home.arpa` on Traefik
([edge01/traefik/dynamic/auth.yml](../../edge01/traefik/dynamic/auth.yml)). Since 2025.10
Authentik needs no Redis.

| Choice | Why |
|---|---|
| UID `25900:25900` for server and worker | the image's UID 1000 is `labadmin` on the VM (R-22) |
| PostgreSQL as UID 70 (image's `postgres`), `cap_drop: ALL` | no root step needed on a fresh volume |
| networks `apps` / `authentik` / `authentik-db` (internal) | only server + worker reach PostgreSQL; PostgreSQL has no route out |
| only `10.27.0.22:9000` published, no 9443 | `backend_guard` limits it to `edge01`; TLS is extension 14+ |
| no Docker socket for the worker | the vendor compose mounts it to manage outposts; a socket is root on the VM. The chunk 12 outpost runs as its own container |
| `AUTHENTIK_LISTEN__TRUSTED_PROXY_CIDRS=10.27.0.21/32` | only Traefik may set `X-Forwarded-For`; Authentik logs the real client IP |
| error reporting, startup analytics, update check off | no data to third parties; upgrades are deliberate |
| blueprint [homelab.yaml](../../auth01/authentik/blueprints/homelab.yaml) mounted at `/blueprints/custom` | groups + enrollment flow are code, reviewed in Git, re-applied on change |

### 10.1 Deploy

```bash
# media01, /opt/homelab/media01 (compose.yml + authentik/blueprints/ copied from the repo)
# secrets: appended to .env on the VM, never printed or committed
printf 'PG_PASS=%s\nAUTHENTIK_SECRET_KEY=%s\n' "$(openssl rand -hex 24)" \
  "$(openssl rand -base64 60 | tr -d '\n')" | sudo tee -a .env >/dev/null
sudo chmod 600 .env
sudo install -d -o 25900 -g 25900 -m 0700 /var/lib/homelab/authentik/data
sudo docker compose config -q && sudo docker compose up -d
# first start: migrations take ~3 min on the HDD; wait for both "healthy"
# edge01: copy traefik/dynamic/auth.yml (live reload)
```

`up -d` also recreates `join` and `jellyfin` once (they moved to the named `apps` network).

### 10.2 Initial setup (admin, from the PC)

1. Open `http://auth.home.arpa/if/flow/initial-setup/`, set the email and a strong password for
   `akadmin` (password manager, never in Git).
2. User settings → MFA devices → add a **TOTP** authenticator for `akadmin`.
3. Afterwards: remove `setup-admin-only` from `auth.yml` (or ask Claude). Check first that
   `akadmin` has a password.

### 10.3 Admin shell (no admin password needed)

```bash
sudo docker compose exec authentik-worker ak shell
```

Used for test identities and test invitations. 2026.x stores passwords in `PasswordDevice`
(`PasswordDevice.set_password(user, pw)` / `.set_unusable_password(user)`); `user.set_password`
raises `NotImplementedError`.

### 10.4 Admin account and recovery

After the setup the admin moved Authentik admin rights to a personal account (superuser, password
+ TOTP, also in `hl-admins`) and **deactivated `akadmin`** (2026-12-06). There is one superuser.
If its password or TOTP is lost, SSH to `media01` is the way back in (break-glass):

```bash
sudo docker compose exec authentik-worker ak create_recovery_key 15 <username>
# prints a one-time link valid for 15 minutes: it logs you in; then set a new password / TOTP
```

The link is a secret: don't paste it in chats or Git.

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | `docker compose ps`; `ps -eo uid,comm` | all healthy; `25900 authentik`, `70 postgres`, nothing as 1000 |
| 2 | blueprint status (`BlueprintInstance` `custom/homelab.yaml`) | `successful`; groups `hl-*` exist |
| 3 | PC: `curl http://auth.home.arpa/-/health/live/` | 200 |
| 4 | during setup: LAN `--resolve auth.home.arpa:80:192.168.0.231` | 403 |
| 5 | `ss -tlpn` on `media01` | only `10.27.0.22:9000` for Authentik |
| 6 | 9000/9443/5432 from `game01`; Jellyfin → `postgresql:5432` | blocked |
| 7 | flow without / bad / expired / reused token | "Invalid invite" (IAM-04) |
| 8 | flow with a valid token | user in `hl-pending` (IAM-03) |

## Chunk 11 — Jellyfin login via Authentik (LDAP)

Jellyfin 12 couldn't load the SSO/OIDC plugin at first, so Jellyfin checks passwords against an
Authentik LDAP outpost (D-13). Since 2026-12-08 browsers can also use single sign-on (11.5); the
apps keep using LDAP. Config as code: [jellyfin-ldap.yaml](../../auth01/authentik/blueprints/jellyfin-ldap.yaml)
(bind flow, provider, application, outpost) and the `ak-ldap` service in
[media01/compose.yml](../../media01/compose.yml).

```text
client --HTTP--> Traefik (edge01) --> Jellyfin --LDAP 3389, network "ldap" (internal)--> ak-ldap --> authentik-server
```

| Choice | Why |
|---|---|
| LDAP instead of OIDC | the SSO plugin targets 10.11 / .NET 9; the official LDAP plugin 24.0.0.0 targets ABI 12.0 |
| bind flow `hl-ldap-bind`: identification + password, no MFA | LDAP clients (TV apps) can't answer MFA (R-29) |
| bind/search mode `direct` | every login and search goes to Authentik live: deactivation works at once, no cache |
| application `jellyfin` bound to `hl-media` (+ the service account) | others get "Insufficient access" on bind |
| outpost as its own container, UID 25902, `read_only`, network `ldap` (internal) + `authentik` | no Docker socket, nothing published; only Jellyfin shares the `ldap` network |
| service account `svc-jellyfin-ldap` with an app-password token | Jellyfin needs to search for users; the account gets `search_full_directory` on **this provider only** (RBAC role `jellyfin-ldap-search`) |
| plugin search filter `memberOf=cn=hl-media,…` | other users aren't even found |
| admin filter matches nothing | no Jellyfin admin via LDAP; admin stays local (break-glass) |
| plugin auto-update off | upgrades are deliberate, like the pinned images |

### 11.1 Authentik side

1. Copy the blueprint to `auth01/authentik/blueprints/` (applied automatically; check
   `BlueprintInstance` `custom/jellyfin-ldap.yaml` = `successful`).
2. In the admin shell (10.3): create `svc-jellyfin-ldap` (type `service_account`, path
   `users/service`), a non-expiring app-password token for it, a policy binding of that user on
   application `jellyfin`, and role `jellyfin-ldap-search` with
   `authentik_providers_ldap.search_full_directory` on provider `jellyfin-ldap` only. Write the
   token key to a root-only file (`/root/homelab-svc-jellyfin-ldap`, 0600), never to the screen.
3. Outpost token: Applications → Outposts → `ldap-jellyfin` → View deployment info → token into
   `.env` as `AK_LDAP_TOKEN` (or read it in the admin shell from `outpost.token`).
4. `sudo docker compose up -d` → `ak-ldap` healthy, outpost shows "connected" in Authentik.

### 11.2 Jellyfin plugin

1. Admin: Dashboard → Plugins → Catalog → **LDAP Authentication** `24.0.0.0` → install.
2. Restart Jellyfin; the log shows `Loaded plugin: LDAP-Auth 24.0.0.0`.
3. With Jellyfin **stopped**, write `jf-config` volume `plugins/configurations/LDAP-Auth.xml`
   (owner `25096:2000`, mode 0600): server `ak-ldap`, port 3389, no SSL/StartTLS, bind user
   `cn=svc-jellyfin-ldap,ou=users,dc=ldap,dc=home,dc=arpa`, bind password from the root-only
   file, base DN `dc=ldap,dc=home,dc=arpa`, search filter
   `(&(objectClass=user)(memberOf=cn=hl-media,ou=groups,dc=ldap,dc=home,dc=arpa))`, admin filter
   that matches nothing, search + username attribute `cn`, UID attribute `uid`, create users
   on, password change off, all libraries. Set `"autoUpdate": false` in the plugin's `meta.json`.
   Then start Jellyfin and delete (`shred -u`) the root-only file: the password now lives only
   in the plugin config (R-31).
4. Users sign in with their **Authentik username** (not email) and password. The Jellyfin
   account is created on the first login.

### 11.3 Offboarding someone from Jellyfin

Deactivating in Authentik stops new logins, but not a session that is already open (R-30):

1. Authentik: Users → user → **Deactivate** (or remove from `hl-media`).
2. Jellyfin: Dashboard → Users → user → **Disable this user**.
3. Jellyfin: Dashboard → Devices → delete the user's devices (ends their sessions).

### 11.4 Break-glass admin

The admin user from the Jellyfin wizard is a local Jellyfin account (Jellyfin's own provider), not
an LDAP user. It keeps working when Authentik or the outpost is down. Its password is in the
admin's password manager, never in Git. Check once: `sudo docker compose stop ak-ldap`, log in
as the local admin, then `sudo docker compose start ak-ldap`.

### 11.5 Browser single sign-on (OIDC, 2026-12-08)

Next to LDAP, not instead of it: the TV and phone apps still log in with username + password.

```text
browser -> Jellyfin /sso/OID/start/authentik -> Authentik login -> Jellyfin /sso/OID/redirect/authentik
```

| Part | Setting |
|---|---|
| Authentik | blueprint [jellyfin-oidc.yaml](../../auth01/authentik/blueprints/jellyfin-oidc.yaml): confidential provider `jellyfin-oidc`, client ID `jellyfin`, strict redirect URI `https://jellyfin.jollyhome.party/sso/OID/redirect/authentik`, hidden application `hl-jellyfin-sso` bound to `hl-media` |
| Jellyfin | plugin **SSO-Auth** (fork MaxRink/jellyfin-plugin-sso `6.4.0.0`, Jellyfin 12 build), provider name `authentik`; the plugin also checks the `groups` claim for `hl-media` |
| Secret | the client secret is generated by Authentik and lives only there and in the plugin config on `media01`, never in Git |

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | `docker compose ps`; `ps -eo uid,comm` | `ak-ldap` healthy as `25902`, nothing as 1000 |
| 2 | `ss -tlpn` on `media01` | no new published port (3389 only inside the `ldap` network) |
| 3 | LDAP search as the service account (one-off container on `media01_authentik`) | only `hl-media` members for the plugin's filter |
| 4 | Jellyfin login `hl-media` user via Traefik | 200, not an admin |
| 5 | wrong password, player, pending, unknown user | 401 |
| 6 | deactivate / remove from `hl-media` | new login 401 (existing session: 11.3) |
| 7 | `ak-ldap` or `authentik-server` stopped | LDAP login 401 quickly; local admin still works |

## Chunk 12 — Forward auth: admin app + world map

Authentik protects two apps that have no login of their own (D-14). Config as code:
[forward-auth.yaml](../../auth01/authentik/blueprints/forward-auth.yaml) (providers, apps,
TOTP step-up, outpost binding), Traefik [middlewares.yml](../../edge01/traefik/dynamic/middlewares.yml),
[admin.yml](../../edge01/traefik/dynamic/admin.yml), [map.yml](../../edge01/traefik/dynamic/map.yml).

```text
client --> Traefik: strip-identity --> forwardAuth --> authentik-server:9000 (embedded outpost)
                                         | 2xx + X-authentik-* headers
                                         v
           admin.* -> media01:8081 (adminapp)      map.* -> game01:8080 (map)
```

| Choice | Why |
|---|---|
| embedded outpost | already runs inside `authentik-server`; no extra container, token or Docker socket |
| `forward_single` provider per app | each app has its own group binding and session; no shared cookie domain |
| outpost path router (priority 200) above the app router (priority 100) | `/outpost.goauthentik.io/*` (login callback) must reach Authentik, not the app, and must not go through forward auth itself |
| `strip-identity` before `authentik` | forwardAuth only overwrites the headers Authentik returns; client copies of others would pass (IAM-02) |
| `trustForwardHeader: false` | Authentik picks the provider by `X-Forwarded-Host`; only Traefik's own value counts |
| `intercept_header_auth: false` | no Basic/Bearer shortcut around the login |
| TOTP step-up: authorization flow with an authenticator-validate stage (`totp`, not configured → deny, threshold 0) | the admin enters a code for every new admin-app session, even when already logged in to Authentik |
| admin page = nginx `return 200` with user/name/groups, plain text, 403 without identity | shows no tokens or cookies; no HTML injection; defence in depth |
| map = static nginx on `game01`, published on `10.27.0.23` only, `backend_guard` copied from `media01` | backend on another VM than the proxy; only `edge01` gets through |

### 12.1 Deploy

```bash
# media01: copy compose.yml, adminapp/nginx.conf, authentik/blueprints/forward-auth.yaml
sudo docker compose up -d adminapp      # blueprint applies on its own (check: successful)
# game01: copy compose.yml, world-map/{nginx.conf,site/}; then
sudo install -m 0644 world-map/30-backend-guard.nft /etc/homelab/services.d/
sudo nft -c -f /etc/nftables.conf && sudo systemctl reload nftables
sudo docker compose up -d map
# edge01: copy middlewares.yml first, then admin.yml and map.yml (live reload)
```

Traefik reloads on every file change: while a file is half-written, routes that use its
middlewares can error for a moment. Copy middlewares first, or write to a temp file and `mv`.

### 12.2 Admin access (admin, in Authentik)

1. The admin's personal account (superuser since `akadmin` was deactivated, 10.4) is in
   `hl-admins` and `hl-map-viewers` and has a TOTP device.
2. Any other admin account needs a TOTP device too (User settings → MFA devices), or the admin
   app refuses it.

### 12.3 World map render (D-15)

uNmINeD CLI on `game01` in `/var/lib/homelab/unmined/` (not in Git: no redistribution allowed).
Install once: download `unmined-cli-linux-x64` from `https://unmined.net/downloads/` over HTTPS,
note the SHA-256, extract as root. Render (by hand, only when wanted; not during tests):

```bash
cd /opt/homelab/game01; U=/var/lib/homelab/unmined; W=/var/lib/docker/volumes/game01_mc-data/_data/world
mc(){ sudo docker compose exec -T minecraft mc-send-to-console "$@"; }
mc save-off; mc save-all flush; sleep 8                       # consistent snapshot
sudo install -d $U/snapshot && sudo cp -a $W/level.dat $W/dimensions $U/snapshot/
mc save-on
sudo chown -R 25084:25084 $U/snapshot; sudo install -d -o 25084 -g 25084 $U/out
sudo docker run --rm --network none --cpus 1 --memory 1g --memory-swap 1g --user 25084:25084 \
  --read-only --tmpfs /tmp -e HOME=/tmp -e DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 \
  -v $U/unmined-cli_0.20.11-dev_linux-x64:/opt/unmined:ro -v $U/snapshot:/world:ro -v $U/out:/out \
  debian:13-slim /opt/unmined/unmined-cli web render --world=/world --dimension=overworld \
  --output=/out --area='r((-2,-1),(0,0))' --imageformat=webp --zoomout=4 --shadows=true -c
# check: no external URLs in index.html, unmined.map.players.js empty; then publish
sudo cp -r $U/out /var/lib/homelab/world-map.new && sudo chown -R root:root /var/lib/homelab/world-map.new
sudo mv /var/lib/homelab/world-map /var/lib/homelab/world-map.old && sudo mv /var/lib/homelab/world-map.new /var/lib/homelab/world-map
sudo rm -rf /var/lib/homelab/world-map.old $U/snapshot $U/out
```

The area covers the explored regions (`ls …/dimensions/minecraft/overworld/region`); widen it
when the world grows, keeping the output ≤ 1 GB. No `--players` (no player positions or names).
On a fresh install before the first render, copy `game01/world-map/site/index.html` (placeholder)
into `/var/lib/homelab/world-map/`.

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | blueprint `custom/forward-auth.yaml` | `successful`; embedded outpost has both providers |
| 2 | `curl -H "Host: admin.home.arpa" http://10.27.0.21/` (also `map`) | 302 to `auth.home.arpa/application/o/authorize/` |
| 3 | same with `X-authentik-username: akadmin` | still 302 |
| 4 | `hl-admins` user with TOTP | page with own name; again TOTP for a new session |
| 5 | logged-in user outside the group | "Permission denied" |
| 6 | `media01` / PC → `10.27.0.23:8080`, PC → `media01:8081` | blocked |
| 7 | `authentik-server` stopped | admin + map 500, join page 200 |

## Chunk 14 — Media requests (JellyBridge + Seerr + download stack)

Decisions D-16 (Authentik on `auth01`) and D-17 (request/download stack); risks R-36–R-38.
**From here on, every Authentik command of chunks 10–12 runs on `auth01` in
`/opt/homelab/auth01`** (same commands, e.g. `sudo docker compose exec -T authentik-worker ak shell`).
`auth01` has no Tailscale: SSH with the `pve` host as jump host:

```bash
ssh -J root@pve labadmin@10.27.0.20      # same key as the other VMs (cloud-init template)
```

### 14.1 Create `auth01` (pve)

```bash
# scripts/pve-create-vms.sh contains the line; on an existing lab create only this VM:
qm clone 9000 120 --name auth01 --full 1
qm set 120 --cores 2 --memory 1536 --balloon 0 --ipconfig0 ip=10.27.0.20/24,gw=10.27.0.1 --onboot 1 --startup order=1
qm disk resize 120 scsi0 10G && qm start 120
```

Then the chunk 03 baseline (`scripts/vm-baseline.sh`, cancel the rollback timer after checking
SSH) and `vm-baseline/resolved-20-home-arpa.conf` → `/etc/systemd/resolved.conf.d/`. The baseline
now also **starts** `nftables` (it only enabled it before, so `systemctl reload nftables` failed
until the first reboot).

### 14.2 Move Authentik (`media01` → `auth01`)

1. Copy `auth01/` to `/opt/homelab/auth01`; `30-backend-guard.nft` → `/etc/homelab/services.d/`,
   `nft -c -f /etc/nftables.conf && systemctl reload nftables`;
   `install -d -o 25900 -g 25900 -m 0700 /var/lib/homelab/authentik/data`.
2. `.env`: carry over `TZ`, `PG_PASS`, `AUTHENTIK_SECRET_KEY`, `AK_LDAP_TOKEN` from
   `media01` **without printing them** (pipe `grep` on one VM into `install -m600 /dev/stdin` on the
   other). Same secret key = sessions, tokens and stored secrets keep working.
3. `docker compose pull`, then `docker compose up -d postgresql` on `auth01`.
4. On `media01`: `docker compose stop ak-ldap authentik-worker authentik-server`, then
   `docker compose exec -T postgresql pg_dump -U authentik -d authentik --no-owner --no-privileges`
   → piped into `psql -v ON_ERROR_STOP=1 -U authentik -d authentik` on `auth01`. Delete any
   local copy of the dump (it holds password hashes).
5. `docker compose up -d` on `auth01`; wait for `authentik-server` healthy.
6. `edge01`: copy `middlewares.yml` first, then `auth.yml` (both now `10.27.0.20:9000`).
7. `media01`: in the `jf-config` volume `plugins/configurations/LDAP-Auth.xml` set
   `<LdapServer>10.27.0.20</LdapServer>` (port stays 3389); deploy the new `compose.yml` with
   `docker compose up -d --remove-orphans` (removes the old Authentik containers; the `ak-db`
   volume stays as a fallback until the next backup round, then
   `docker volume rm media01_ak-db`).
8. `media01` RAM: `qm set 122 --memory 4608`, `qm shutdown 122 && qm start 122`.

### 14.3 Download stack (`media01`)

```bash
for s in seerr:25055:2000 radarr:25078:2000 sonarr:25089:2000 prowlarr:25069:25069 qbittorrent:25068:2000; do
  IFS=: read n u g <<<"$s"; sudo install -d -o $u -g $g -m 0750 /var/lib/homelab/$n; done
sudo install -d -o root -g media -m 2775 /srv/media/downloads/{movies,shows,incomplete} /srv/media/jellybridge
sudo chown 25096:2000 /srv/media/jellybridge          # JellyBridge writes its placeholder library here
sudo docker compose up -d
```

- LinuxServer images in non-root mode need a `/run` tmpfs owned by the container UID (in
  `compose.yml`); without it s6 stops with "/run belongs to uid 0".
- Paths: Radarr/Sonarr see `/srv/media` as `/data`, qBittorrent sees only `/srv/media/downloads`
  as `/data/downloads`. Same path inside every container → no remote path mappings, and
  `downloads/` → `library/` are hardlinks.
- `UMASK: "002"` on qBittorrent, Radarr and Sonarr: files are group-writable for `media`. Without
  it qBittorrent writes 0644 files that Radarr (another UID) may not hardlink under the kernel's
  `fs.protected_hardlinks`, and Radarr silently copies instead (found in DL-04).
- Configured by API from `media01` (localhost reaches the published ports; the guard only filters
  traffic from outside):
  - qBittorrent: password generated on the VM (`/opt/homelab/media01/secrets/qbittorrent.pass`,
    0600), save path `/data/downloads`, temp `/data/downloads/incomplete`, categories
    `radarr` → `movies`, `sonarr` → `shows`, UPnP off, no inbound port, ratio 1.0 / 24 h seeding,
    upload 2 MB/s, auth bypass only for `10.27.0.21/32` (after forward auth), host-header list
    `torrent.home.arpa;qbittorrent;10.27.0.22;localhost` (`qbittorrent` is needed for
    Radarr/Sonarr: "Unable to connect" otherwise). qBittorrent 5 answers a good login with `204`.
  - Radarr/Sonarr: `AuthenticationMethod External` in `config.xml` (R-38); root folders
    `/data/library/movies` and `/data/library/shows`; download client qBittorrent
    (`qbittorrent:8090`, category `radarr`/`sonarr`); hardlinks on (default).
  - Prowlarr: applications Radarr (`http://radarr:7878`) and Sonarr (`http://sonarr:8989`), full
    sync. **No indexers** are added by Claude: the admin picks them, legal content only (R-26, R-37).
- `media01` guard: the reject list now has `5055, 7878, 8989, 9696, 8090` too (INC-01 rule).
- `auth01/authentik/blueprints/forward-auth.yaml`: four more proxy providers + apps bound to
  `hl-admins` with the TOTP step-up flow; the embedded outpost list stays in this one file.
  Apply: `docker compose exec -T authentik-worker ak apply_blueprint /blueprints/custom/forward-auth.yaml`.
- `edge01`: `dynamic/requests.yml`, `dynamic/downloads.yml`; zones with `requests`, `radarr`,
  `sonarr`, `prowlarr`, `torrent` (serial `2026120601`).

### 14.4 JellyBridge plugin (`media01`)

Version from the plugin manifest
(`https://raw.githubusercontent.com/kinggeorges12/JellyBridge/refs/heads/main/manifest.json`):
`5.3.12.0` for Jellyfin 12 (ABI `12.0.0`), MD5 `3F12FB3DBC52CAD427EE0743BCCB3563`. Installed by hand
like the LDAP plugin, so no extra repository is added to Jellyfin:

```bash
P=$(sudo docker volume inspect -f '{{.Mountpoint}}' media01_jf-config)/plugins
curl -fsSL -o jb.zip https://github.com/kinggeorges12/JellyBridge/releases/download/v5.3/JellyBridge-5.3.12.0.zip
md5sum jb.zip          # must match the manifest
sudo install -d -o 25096 -g 2000 "$P/JellyBridge_5.3.12.0"   # unzip JellyBridge.dll + meta.json into it, owner 25096
sudo docker compose restart jellyfin    # log: "Loaded plugin: JellyBridge 5.3.12.0"
```

### 14.5 Admin steps (browser)

1. **Seerr** `http://requests.home.arpa` → setup: "Jellyfin", URL `http://jellyfin:8096` (internal
   Docker name), external URL `http://jellyfin.home.arpa`, log in with the **local Jellyfin admin**
   (LDAP users are not Jellyfin admins). Sync libraries Movies + Shows.
   Services: Radarr `radarr` port `7878`, Sonarr `sonarr` port `8989`, API keys from
   `radarr.home.arpa` / `sonarr.home.arpa` → Settings → General; root folders and quality profiles
   from the dropdowns. Users: import the Jellyfin users; leave "auto-approve" off (R-37).
   **File size** (2026-12-08): Radarr and Sonarr → Settings → Profiles: no `Remux-1080p` in the HD
   profiles; Settings → Quality: every 1080p quality preferred 35, max 70 MB/min (a 2 h film ≈ 4 GB,
   at most ≈ 8.4 GB). Without it Radarr ranks quality before size and grabs 40 GB remuxes.
2. **JellyBridge** (Jellyfin Dashboard → Plugins → JellyBridge): Seerr URL `http://seerr:5055`,
   API key from Seerr → Settings → General; library directory `/media/jellybridge`; "Respect user
   permissions" on; under **Import Discover Content** pick a region and at least one network
   (Netflix, Disney+, …) and save; then create the Discover library with the (?) Setup button.
   Without a network the button fails with "Failed to create network folders" (log: "No networks
   configured"). Disable the JellyBridge
   library in Seerr's Jellyfin library list (else requests show as "available").
3. **Prowlarr** `http://prowlarr.home.arpa`: add indexers for content you have the rights to;
   they sync to Radarr/Sonarr by themselves. Radarr/Sonarr refuse an indexer whose test search
   returns nothing in their categories. Internet Archive cannot be used: archive.org stalls
   requests with Prowlarr's user agent (curl or a browser get through in under a second).
4. Test DL-04: favourite a title in the JellyBridge library as an `hl-media` user → request in
   Seerr → approve → Radarr grabs → file in `/srv/media/library/movies` with link count 2.
   If the film does not show in Jellyfin: Dashboard → Libraries → Scan All Libraries.

### Checks

| # | Check | Expected |
|---|---|---|
| 1 | `docker compose ps` on `auth01` and `media01` | all `healthy` |
| 2 | every route through Traefik (`Host:` to `10.27.0.21`) | join 200; auth, jellyfin 302; admin, map, radarr, sonarr, prowlarr, torrent 302 to the Authentik login; requests 200/307 |
| 3 | from `game01`: `10.27.0.22:5055/7878/8090`, `10.27.0.20:9000/3389` | all time out (DL-03) |
| 4 | from `edge01`: `10.27.0.20:3389` | times out (only `media01`) |
| 5 | Jellyfin log after a login | LDAP bind to `10.27.0.20`; `hl-media` only |
| 6 | `stat -c %h` on an imported file in `library/` | `2` (hardlink, no copy) |

## Chunk 15 — `jollyhome.party` (ADR-0008)

### 15.1 HTTPS on the new domain

What is already live (2026-12-08): CoreDNS answers `home.arpa` **and** `jollyhome.party` from the
same zone files (no `$ORIGIN` in them any more); `edge01` accepts 443 (`services.d/20-web.nft`);
`pve-profile home` forwards 443 → `edge01`. Nothing listens on 443 yet.

What is in Git but **not deployed** until the token exists: Traefik `websecure` entrypoint +
Let's Encrypt resolver `le` (DNS-01, Cloudflare) + `traefik-acme` volume, every route on
`websecure`, `dynamic/redirects.yml` (port 80: `*.home.arpa` → same name on the new domain, the
new domain → HTTPS), Authentik providers on `https://<name>.jollyhome.party`, Jellyfin
`PublishedServerUrl` on HTTPS, join page links. Deploying `traefik/dynamic` alone would break every
route (they point at an entrypoint the running Traefik doesn't have): always deploy `compose.yml`
and `traefik/` together and recreate Traefik.

Tested before deploy (2026-12-08): the new Traefik config in a throwaway container on
`127.0.0.1:18080/18443` on `edge01`: HTTPS routes 200, both redirects 302 with path and query
kept, unknown hosts 404, security headers present. Lesson from that test: one template error in a
single dynamic file makes Traefik drop **all** file routes, so always test a changed dynamic
directory this way first.

**Admin steps**

1. Cloudflare dashboard → My Profile → API Tokens → Create Token → template **Edit zone DNS** →
   Zone Resources: *Include → Specific zone → jollyhome.party*. Nothing else; no IP filter is
   needed (the laptop moves). Copy the token once.
2. Put it on `edge01` yourself (Claude does not handle the token):
   ```powershell
   ssh -t -i $HOME\.ssh\pve labadmin@<ts-edge01> "sudo nano /opt/homelab/edge01/.env"
   ```
   Add the line `CF_DNS_API_TOKEN=<token>` and save. The file stays `0600 root`.
3. Tailscale console → DNS → Nameservers → Add nameserver → Custom: `<ts-edge01>`, *Restrict to
   domain* `jollyhome.party` (next to the existing `home.arpa` entry).

**Switch (Claude, after steps 1–3)**

1. `edge01`: copy `compose.yml` + `traefik/`, set `DOMAIN=jollyhome.party` in `.env`,
   `docker compose up -d traefik`. Watch the log for the certificate (`acme.json` gets the
   wildcard; first issue takes about a minute because of the DNS propagation check).
2. `auth01`: copy the blueprints, then
   `docker compose exec -T authentik-worker ak apply_blueprint /blueprints/custom/forward-auth.yaml`
   (and `jellyfin-ldap.yaml` for the launch URLs). Then the embedded outpost's `authentik_host`
   (set by hand in chunk 12, **not** in the blueprint: a `config:` block there would replace the
   whole outpost config) → `https://auth.jollyhome.party/`, in `ak shell`:
   `o = Outpost.objects.get(managed="goauthentik.io/outposts/embedded"); c = o.config;
   c.authentik_host = "https://auth.jollyhome.party/"; o.config = c; o.save()`. Without it every
   forward-auth login still redirects to `http://auth.home.arpa`.
3. `media01`: `DOMAIN=jollyhome.party` in `.env`, `docker compose up -d jellyfin join`; qBittorrent
   host-header list gets `torrent.jollyhome.party` (API, `web_ui_domain_list`), or the UI answers 401/403.
4. Re-point devices: Jellyfin apps on the TV and phones to `https://jellyfin.jollyhome.party`;
   Seerr → Settings → General → Application URL to `https://requests.jollyhome.party`.

**Rollback**: put the previous `traefik/` and `compose.yml` back from Git (`git show <commit>:...`),
`DOMAIN=home.arpa` in `.env` on `edge01` and `media01`, `docker compose up -d`, re-apply the old
blueprints. DNS needs no rollback (it serves both names).

### Checks (15.1)

| # | Check | Expected |
|---|---|---|
| 1 | `https://<name>.jollyhome.party` for join, auth, jellyfin, requests, admin, map, radarr, sonarr, prowlarr, torrent, from LAN and Tailscale | trusted certificate (Let's Encrypt, `*.jollyhome.party`); same status codes as chunk 14 check 2 |
| 2 | `http://jellyfin.home.arpa/web/` | 302 → `https://jellyfin.jollyhome.party/web/` |
| 3 | IAM-01/02, MAP-01–03, JEL-01/02 again | unchanged |
| 4 | public DNS (`1.1.1.1`) for `admin.jollyhome.party` | NXDOMAIN (nothing internal is published) |

Result 2026-12-08: certificate `CN=jollyhome.party`, SAN `*.jollyhome.party`, issuer Let's Encrypt
YR2, valid until 2027-03-08 (Traefik renews 30 days before). Checks 1, 2 and 4 PASS from the PC
over Tailscale and over the LAN path; check 3: no-session and forged-header requests on `admin`
and `map` go to the login, the wrong-password Jellyfin login answers 401 (the LDAP chain runs).
Public DNS check from `edge01` (not from the PC: its Split DNS answers first): every name
NXDOMAIN at `1.1.1.1`.

### 15.4 Torrent exit through `vps01`

qBittorrent has no network of its own: it runs in gluetun's network namespace (`network_mode:
service:gluetun`), and gluetun's only route out is a WireGuard tunnel to `vps01`, which SNATs it
to the Oracle public IP. gluetun's firewall is the kill switch. Tunnel addresses: `vps01`
10.99.0.1, `media01` 10.99.0.2. Peer port 51413 (TCP+UDP) is forwarded back by `vps01`.

1. `vps01` (see [oracle/vps01.md](../../oracle/vps01.md) section 6c): `wireguard-tools`, key in
   `/etc/wireguard/wg0.key`, `wg0.conf` from `oracle/torrent-exit/wg0.conf.example`,
   `mc-forward.nft` (now also the tunnel rules), iptables INPUT UDP 51820 + FORWARD `wg0`↔`enp0s6`
   (live and in `rules.v4`), `systemctl enable --now wg-quick@wg0`.
2. Admin, OCI console: ingress UDP 51820, TCP 51413 and UDP 51413 from `0.0.0.0/0`
   (destination port).
3. `media01`: `apt install --no-install-recommends wireguard-tools` (only for `wg genkey`); key in
   `secrets/wg-torrent.key`; `secrets/wg-torrent.conf` from
   `media01/gluetun/wg-torrent.conf.example` (root, 0600). Test first with a throwaway
   `docker run ... qmcgaw/gluetun` and the same file: the log must show "Public IP address is"
   with `vps01`'s IP.
4. `docker compose up -d gluetun qbittorrent`. Radarr/Sonarr need no change: gluetun carries the
   network alias `qbittorrent` and publishes `10.27.0.22:8090`.
5. qBittorrent preferences (API or UI): listening port 51413, UPnP off, no random port.

**Gotcha**: if gluetun is *recreated*, qBittorrent must be recreated too (it would otherwise keep
a dead namespace); compose's `depends_on ... restart: true` does that when both are in one
`docker compose up`. A tunnel drop alone needs nothing: WireGuard picks up again by itself.

**Rollback**: `compose.yml` from `/var/tmp/compose.pre154.yml` (or Git), `docker compose up -d
qbittorrent && docker compose rm -sf gluetun`; on `vps01` `systemctl disable --now wg-quick@wg0`,
`/etc/mc-forward.nft.bak-20261208` and `rules.v4.bak-154` back. qBittorrent config backup:
`/var/tmp/qbittorrent-pre154.tar`.

### Checks (15.4)

| # | Check | Expected |
|---|---|---|
| 1 | `docker exec media01-qbittorrent-1 curl -s https://ipinfo.io/ip` | `vps01`'s public IP, not the home IP |
| 2 | `wg-quick@wg0` stopped on `vps01`, same request + capture on `media01` | request fails, 0 packets outside the tunnel |
| 3 | `qbittorrent:8090` from Radarr/Sonarr, `https://torrent.jollyhome.party` | 200 / forward-auth login |
| 4 | `nft list chain inet mcfwd forward` on `vps01` | "torrent out" counts, "forwards nothing else" stays 0 |

Result 2026-12-08: all four PASS (record DL-06).

### 15.3 Jellyfin from the internet, behind Authentik

1. `auth01`: blueprint `forward-auth.yaml` (provider `jellyfin-forward-auth`, application
   `hl-jellyfin-web` hidden with `blank://blank`, bound to `hl-media`, on the embedded outpost);
   `docker compose exec -T authentik-worker ak apply_blueprint /blueprints/custom/forward-auth.yaml`.
2. `edge01`: `traefik/dynamic/jellyfin.yml` with the `jellyfin-public` routers (test in a throwaway
   Traefik first, see 15.1).
3. `jellyfin.jollyhome.party` in `public-hosts.lst` (planned after R-40; the admin chose to do it first, 2026-12-08)
   on `vps01` + `systemctl reload haproxy`, then the DNS-only record `jellyfin` at Cloudflare.

Test the gate before step 3 from `vps01` (no port in the Host header, or Authentik answers 404):
`curl --haproxy-protocol -H "Host: jellyfin.jollyhome.party" --resolve jellyfin.jollyhome.party:8443:<ts-edge01> https://jellyfin.jollyhome.party:8443/web/`
→ 302 to `auth.jollyhome.party`.

**Gotcha (seen 2026-12-08)**: "works from outside and over Tailscale, not in the app at home". Not a
fault: the home router resolves the public record, so the app meets the Authentik login it cannot
show. Fix per device: Tailscale on (or DNS `192.168.0.231` while the laptop is home).

**Rollback**: remove the two `jellyfin-public*` routers (or the HAProxy line); the Authentik
application can stay, it is unused without the router.
