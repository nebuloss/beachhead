#!/bin/sh
# Remove persistence. RUN ON THE DEVICE (busybox).
# Erasing the icons partition makes the boot vector extract nothing -> the device
# returns to stock behavior on the next boot. In-memory changes from the current
# boot (dropbear config, telnetd) persist until reboot.
set -e
echo "erasing icons partition..."
nvrammanager -e -p icons
echo "done. reboot for full stock behavior."
echo "note: this does not undo this boot's running dropbear/telnetd; reboot to clear."
