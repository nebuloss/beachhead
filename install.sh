#!/bin/sh
# Install the icons persistence payload. RUN ON THE DEVICE (busybox).
# Writes icons.tgz into the `icons` flash partition and verifies by read-back.
#
#   sh install.sh /tmp/icons.tgz
#
# Reversible with uninstall.sh (nvrammanager -e -p icons).
set -e
TGZ="${1:-/tmp/icons.tgz}"
[ -s "$TGZ" ] || { echo "no payload at $TGZ" >&2; exit 1; }

echo "writing $TGZ -> icons partition..."
nvrammanager -w "$TGZ" -p icons

echo "read-back verify..."
nvrammanager -r /tmp/icons.verify -p icons
WANT=$(md5sum "$TGZ"            | awk '{print $1}')
GOT=$(md5sum  /tmp/icons.verify | awk '{print $1}')
# the partition may be larger than the payload; compare the leading bytes
GOTHEAD=$(dd if=/tmp/icons.verify bs=1 count=$(wc -c < "$TGZ") 2>/dev/null | md5sum | awk '{print $1}')
rm -f /tmp/icons.verify
if [ "$WANT" = "$GOT" ] || [ "$WANT" = "$GOTHEAD" ]; then
    echo "OK: icons partition matches payload ($WANT)"
    echo "reboot to activate; confirm key-SSH on :20001 afterwards."
else
    echo "MISMATCH: wrote $WANT but read $GOT / head $GOTHEAD" >&2
    exit 1
fi
