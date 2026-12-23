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

`payload/00-zzpatch.tmpl` (installed as `/etc/hotplug.d/iface/00-zzpatch`), once
per boot via a `/tmp` lock:

1. writes `/etc/dropbear/authorized_keys` from embedded **public** keys
   (self-contained — no nvram read, no network);
2. sets dropbear `SysAccountLogin='on'` and `Port='20001 -L'`, then restarts
   dropbear;
3. starts a `telnetd -l /bin/sh` safety net (optional).

### dropbear key-SSH gotchas (both required)

- **`SysAccountLogin=on`** → init omits `-C`, so dropbear uses the Linux account
  and reads `authorized_keys`. With `-C` it uses TP-Link's custom account system
  and **ignores** the file, so key auth fails.
- **`-L`** (TP-Link "enable SSH session login", passed via the `Port '20001 -L'`
  hack) → otherwise dropbear authenticates but refuses **exec and pty**
  (`exec/PTY request failed on channel 0`).

## Install / remove

- Build: `./build-icons.py authorized_keys` → `icons.tgz`.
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

## Open item — agent persistence

The `unifi-ax10` agent binary (~2.5 MB) currently deploys **transiently** to
tmpfs (`deploy-agent.sh`). The `icons` partition (128 KB) is far too small to
hold it. Options to make it persistent: store the binary in a larger free flash
partition and have `00-zzpatch` stage it to tmpfs and launch it at boot, or
compress/strip further. Unresolved.
