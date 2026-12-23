#!/bin/sh
# Stage the unifi-ax10 agent binary onto the device's tmpfs and, if run-args are
# given, execute it. Transient (RAM) deploy: it does NOT survive a reboot.
#
# Persistent storage of the ~2.5 MB binary is an open item (the icons partition
# is only 128 KB); see README "open items".
#
# Provide the device SSH command via $SSH (it receives a remote command as its
# args, and forwards stdin). Example wrapper ssh-device.sh:
#     exec ssh -o ProxyCommand="ssh -W %h:%p <JUMP_HOST>" -p 20001 \
#       -i ~/.ssh/id_rsa root@<DEVICE_IP> "$@"
#
# Usage:
#     SSH='./ssh-device.sh' ./deploy-agent.sh unifi-ax10.arm                 # stage only
#     SSH='./ssh-device.sh' ./deploy-agent.sh unifi-ax10.arm collect wl0.1   # stage + run
set -e
: "${SSH:?set SSH to the device ssh command, e.g. SSH=./ssh-device.sh}"
BIN="${1:?usage: deploy-agent.sh <binary> [agent args...]}"; shift
[ -s "$BIN" ] || { echo "no binary at $BIN" >&2; exit 1; }

$SSH "cat > /tmp/unifi-ax10 && chmod +x /tmp/unifi-ax10" < "$BIN"
echo "staged /tmp/unifi-ax10 ($(wc -c < "$BIN") bytes)"
if [ "$#" -gt 0 ]; then
    echo "running: /tmp/unifi-ax10 $*"
    $SSH "/tmp/unifi-ax10 $*"
fi
