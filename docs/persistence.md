# Persistence design — boot-time root code-exec via the `icons` partition

How `beachhead` runs custom root code on every boot of a stock, secure-booted
Archer AX10 with no writable persistent filesystem. Validated across real
reboots.

## Constraints

- **Secure boot is on (MFG-secure):** measured `btrm_boot=1`, `boot_secure=0`.
  The BootROM/CFE accept only a Broadcom BTRM-signed image, so the firmware
  image cannot be modified — we have no signing key. Secure boot gates the
  *image*, not *userland*.
- **No writable persistent FS:** `/` and `/root` are read-only squashfs, `/etc`
  is a ramfs rebuilt each boot, and `/overlay` `/mnt` `/data` `/tmp` are tmpfs.
  The only durable store is raw flash partitions via `nvrammanager`
  (↔ `/dev/flash_chrdev`). So custom state must be re-applied from flash at each
  boot.

## The boot vector

`/etc/init.d/boot` (START=10) calls `agile_config_replace_logo()`, which as root
runs roughly:

```sh
nvrammanager -r /tmp/icons.tar -p icons
[ -s /tmp/icons.tar ] && { cd /tmp; tar -xzf /tmp/icons.tar; }
```

gated by `uci get profile.@agile_config[0].support -c /etc/profile.d` == `yes`
(true on this unit). So every boot the cosmetic `icons` partition (#17,
`0xf70000`, 128 KB, normally empty) is read and **gzip-tar-extracted into /tmp as
root**.

## The escape

busybox 1.19.4 `tar` blocks `../` traversal but follows **symlink members**
(CVE-2011-5325 class). Our archive has two members:

1. a symlink `S` → `/etc/hotplug.d/iface` (absolute), then
2. a regular file `S/00-zzpatch`.

busybox creates the symlink, then writes the second member *through* it into the
real `/etc/hotplug.d/iface/`. The hotplug handler sources scripts there as root
on every iface event, so the payload runs within seconds of boot. See
`build-icons.py` for exact archive construction.

## The payload

Fully **self-contained** — the archive carries our own SSH server, the UniFi
agent, and its config, so no boot-time fetch and no external dependencies. The
members `ax10db` (our dropbear, `dropbear/`), `ax10` (the C agent, `unifi-ax10`),
`ax10.key` (adopt key) and `ax10.cfg` (wifi/vlan config) extract to `/tmp`.

`payload/00-zzpatch.tmpl` (installed as `/etc/hotplug.d/iface/00-zzpatch`), once
per boot via a `/tmp` lock committed only after the mgmt network is up:

1. starts `telnetd -l /bin/sh` first and unconditionally — the recovery net;
2. finds the mgmt IP (`br-lan`, else default-route src, else any `10.x`);
3. **our own dropbear**: adds a uid-0 login user `bh` with a writable tmpfs home
   (for `authorized_keys`, since `/root` is read-only squashfs), the embedded
   **public** keys there, then launches `ax10db -R -p <ip>:20002`;
4. **the agent**: launches `ax10 -daemon -key-file … -cfg …` — the stored adopt
   key keeps it adopted (no re-adopt), and `-cfg` applies the stored wifi/vlan
   config immediately so the SSIDs come up before the controller answers.

### our-own-dropbear gotchas

- read [`../dropbear/README.md`](../dropbear/README.md): it's an ed25519-only
  build (authorized keys + recovery key must be ed25519, not RSA).
- bind the **explicit mgmt IP** — `0.0.0.0` resolves to loopback on this unit
  (a getaddrinfo quirk), so dropbear would be unreachable otherwise.
- the login shell must be listed in **`/etc/shells`** or dropbear rejects the
  user ("has invalid shell"); the payload adds `/bin/ash`.
- `-R` lazily generates an ed25519 host key on first connect (fast, no secret
  shipped); the host key changes each boot, so recover with
  `StrictHostKeyChecking=no`.

## Install / remove

- Build: `./build-icons.py authorized_keys --agent ax10 --dropbear ax10db
  --authkey authkey.hex --config pushed.cfg --inform-url URL` → `icons.tgz`.
- Install (on device): `sh install.sh /tmp/icons.tgz`
  (`nvrammanager -w icons.tgz -p icons`, read-back md5 verify).
- Remove: `sh uninstall.sh` (`nvrammanager -e -p icons`) → the vector extracts
  nothing → stock behavior on next boot. Fully reversible.

## Recovery if access is lost

Re-root via the config-restore command injection (CVE-2022-30075): over a LAN
SOCKS proxy to the admin network, craft a restore payload that injects `telnetd`
into the `autoreboot` cron `<day>` field and sets `<time>` a few minutes ahead in
**device-local time** (the unit runs UTC-12; its HTTP `Date` header and the
authenticated `admin/time?form=settings` API reveal the clock). After the
restore-triggered reboot, `telnetd` starts at that minute, restoring a root
shell. Tooling (TP-Link config crypto + restore client) is kept separate from
this repo.

## Agent persistence — resolved

The original Go agent (~6 MB) could not fit `icons`. It was reimplemented in C
(`unifi-ax10/csrc`, ~34 KB) linking the device's own OpenSSL/zlib/glibc, and the
SSH server was rebuilt as a trimmed ed25519-only dropbear (~108 KB, `dropbear/`).
Both, plus the adopt key and wifi/vlan config, now fit the 128 KB partition with
room to spare (~78 KB archive), so persistence is fully self-contained with no
boot-time fetch. `deploy-agent.sh` remains for transient (non-persistent) testing.
