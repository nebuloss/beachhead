# beachhead

Boot-time persistence and deploy tooling for a **stock TP-Link Archer AX10**
(HW v1, Broadcom BCM6750). It establishes a foothold for custom root userland —
and for the companion [`unifi-ax10`](../unifi-ax10) agent — on firmware that has
**no writable persistent filesystem** and **secure boot (MFG-secure) enabled**,
so the firmware image itself cannot be modified.

> ⚠️ Private tooling for a device we own and are authorized to modify. It runs
> arbitrary root code at boot. Everything here is **reversible** and
> **self-contained in the router** (no server, LAN fetch, or internet at boot).

## Why this exists

Reflashing a custom image is blocked: the BootROM/CFE enforce a Broadcom
BTRM-signed image (measured `btrm_boot=1`, `boot_secure=0` ⇒ MFG-secure), and we
hold no signing key. But secure boot gates the *image*, not *userland* — so we
re-apply custom root state from flash on **every boot**, atop the sealed stock
rootfs.

The filesystem gives us nowhere to persist: `/` and `/root` are read-only
squashfs, `/etc` is a ramfs rebuilt each boot, and `/overlay` `/mnt` `/data`
`/tmp` are tmpfs. The only durable store is raw flash partitions via
`nvrammanager`.

## The mechanism (see [docs/persistence.md](docs/persistence.md))

1. The stock boot script reads the cosmetic **`icons`** flash partition at
   START=10 and gzip-tar-extracts it into `/tmp` **as root**.
2. Our tar abuses a busybox `tar` **symlink escape** (CVE-2011-5325 class) to
   drop a script into `/etc/hotplug.d/iface/`, which the hotplug handler then
   sources as root seconds into boot.
3. That payload (`payload/00-zzpatch.tmpl`) installs our SSH keys, fixes the
   dropbear config for key auth + session login, and starts a telnet safety net.

## Usage

Build the payload (on a build host, needs `python3`):

```sh
./build-icons.py path/to/authorized_keys           # -> icons.tgz
```

Stage `icons.tgz` onto the device (e.g. `scp`/stdin over your recovery SSH),
then **on the device**:

```sh
sh install.sh /tmp/icons.tgz        # nvrammanager -w ... -p icons + read-back verify
```

Reboot to confirm the payload runs. To remove persistence entirely:

```sh
sh uninstall.sh                     # nvrammanager -e -p icons  (partition empty = stock behavior)
```

Deploy the agent binary (transient / RAM; see the open item below):

```sh
SSH='./ssh-device.sh' ./deploy-agent.sh unifi-ax10.arm   # stage to /tmp, optionally run
```

## Status / open items

- **Persistence of the boot payload:** validated across real reboots.
- **Agent persistence:** the `unifi-ax10` binary (~2.5 MB) is currently deployed
  **transiently** to tmpfs. The `icons` partition is only 128 KB, so persistent
  storage needs a larger free partition or a staged-from-flash loader — open.
- **Recovery** if access is lost: re-root via the config-restore command
  injection (CVE-2022-30075) over a LAN proxy, injecting `telnetd` into the
  autoreboot cron. Documented in `docs/persistence.md`; tooling kept separate.

## Target device

TP-Link Archer AX10 / AX1500, HW v1 — BCM6750 (BCM63178), ARMv7, Linux 4.1.x,
stock TP-Link firmware. Flash: 16 MB SPI; `icons` = partition #17 @ `0xf70000`,
128 KB.
