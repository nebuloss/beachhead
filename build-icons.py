#!/usr/bin/env python3
"""Build the self-contained `icons` persistence payload (icons.tgz) for the AX10.

Everything ships inside the 128 KB `icons` partition -- no boot-time network
fetch, no external dependencies. The stock boot vector extracts the gzip tar
into /tmp as root (`cd /tmp; tar -xzf`); see docs/persistence.md.

Archive members:
    1. symlink  S              -> /etc/hotplug.d/iface   (absolute)
    2. file     S/00-zzpatch   -> the boot payload, 0755 (symlink escape into
                                  the real /etc/hotplug.d/iface/, sourced as root
                                  by the hotplug handler on every iface event)
    3. file     ax10           -> /tmp/ax10    the UniFi agent (C), 0755
    4. file     ax10db         -> /tmp/ax10db  our own dropbear, 0755
    5. file     ax10.key       -> /tmp/ax10.key  stored adopt key hex, 0600  [secret]
    6. file     ax10.cfg       -> /tmp/ax10.cfg  bootstrap wifi/vlan config, 0600 [secret]

Members 1-2 use the busybox tar symlink escape (CVE-2011-5325 class) to plant
the boot script; members 3-6 are plain files that land in /tmp directly.

Usage:
    ./build-icons.py AUTHORIZED_KEYS --agent ax10 --dropbear ax10db \
        --authkey authkey.hex --config pushed.cfg --inform-url URL [-o icons.tgz]

AUTHORIZED_KEYS holds the SSH *public* keys to authorize (one per line).
The partition is 128 KiB; the build refuses an archive that would not fit.
"""
import argparse
import io
import os
import sys
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
ICONS_PART_BYTES = 128 * 1024


def _file_member(tf, name, path, mode):
    with open(path, "rb") as f:
        data = f.read()
    ti = tarfile.TarInfo(name)
    ti.size = len(data)
    ti.mode = mode
    ti.uid = ti.gid = 0
    tf.addfile(ti, io.BytesIO(data))
    return len(data)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("authorized_keys", help="file of SSH public keys to authorize")
    ap.add_argument("--agent", required=True, help="path to the ax10 C agent binary")
    ap.add_argument("--dropbear", required=True, help="path to the dropbear binary")
    ap.add_argument("--authkey", required=True, help="file with the 32-hex adopt key")
    ap.add_argument("--config", required=True, help="file with the bootstrap system_cfg")
    ap.add_argument("--inform-url", required=True, help="controller inform URL")
    ap.add_argument("-o", "--out", default="icons.tgz")
    ap.add_argument("-t", "--template", default=os.path.join(HERE, "payload", "00-zzpatch.tmpl"))
    args = ap.parse_args()

    with open(args.authorized_keys) as f:
        keys = f.read().strip()
    if not keys or "ssh-" not in keys:
        print("refusing: authorized_keys has no ssh public key", file=sys.stderr)
        return 2
    with open(args.authkey) as f:
        authkey = f.read().strip()
    if len(authkey) != 32 or any(c not in "0123456789abcdefABCDEF" for c in authkey):
        print("refusing: authkey is not 32 hex chars", file=sys.stderr)
        return 2
    with open(args.template) as f:
        payload = (f.read()
                   .replace("@@KEYS@@", keys)
                   .replace("@@INFORM_URL@@", args.inform_url)
                   .encode())

    with tarfile.open(args.out, "w:gz") as tf:
        link = tarfile.TarInfo("S")
        link.type = tarfile.SYMTYPE
        link.linkname = "/etc/hotplug.d/iface"
        link.mode = 0o777
        tf.addfile(link)

        script = tarfile.TarInfo("S/00-zzpatch")
        script.size = len(payload)
        script.mode = 0o755
        script.uid = script.gid = 0
        tf.addfile(script, io.BytesIO(payload))

        n_agent = _file_member(tf, "ax10", args.agent, 0o755)
        n_db = _file_member(tf, "ax10db", args.dropbear, 0o755)
        _file_member(tf, "ax10.key", args.authkey, 0o600)
        n_cfg = _file_member(tf, "ax10.cfg", args.config, 0o600)

    size = os.path.getsize(args.out)
    print(f"wrote {args.out} ({size} bytes / {ICONS_PART_BYTES} partition)")
    print(f"  payload script {len(payload)} B, agent {n_agent} B, dropbear {n_db} B, config {n_cfg} B")
    if size > ICONS_PART_BYTES:
        print(f"REFUSING: {size} B exceeds the {ICONS_PART_BYTES} B icons partition", file=sys.stderr)
        os.remove(args.out)
        return 1
    print(f"  fits with {ICONS_PART_BYTES - size} B to spare")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
