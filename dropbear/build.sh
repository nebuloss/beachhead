#!/bin/sh
# Reproducibly cross-build the trimmed dropbear SSH server for the AX10 beachhead.
#
# Runs on the build host (NOT dev-code). Needs the Bootlin glibc-2.26 toolchain
# matching the device (armv5-eabi--glibc--stable-2018.02-1, GCC 6.4), which links
# GLIBC <= 2.25 and the device's /lib/ld-linux.so.3. Output: ./dropbear (stripped,
# ~108 KB), linking only the device's libc/libutil/libcrypt (no bundled libs).
#
# Usage:  sh build.sh [TOOLCHAIN_DIR] [DROPBEAR_VERSION]
set -e
TC="${1:-$HOME/x-tools/armv5-eabi--glibc--stable-2018.02-1}"
VER="${2:-2022.83}"
HERE=$(cd "$(dirname "$0")" && pwd)

export PATH="$TC/bin:$PATH"
export LD_LIBRARY_PATH="$TC/lib"          # cc1 needs the toolchain's bundled libmpfr

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"
curl -sSL -o db.tar.bz2 "https://matt.ucc.asn.au/dropbear/releases/dropbear-$VER.tar.bz2"
tar xf db.tar.bz2
cd "dropbear-$VER"

# Fix the upstream bug: an unguarded fuzzing shim in sysoptions.h force-enables
# DSS (`#define DROPBEAR_DSS 1` with no `#if DROPBEAR_FUZZ` wrapper), dragging in
# all of libtommath. Neutralize it so localoptions.h (DSS off) takes effect.
sed -i 's/^#define DROPBEAR_DSS 1$/#define DROPBEAR_DSS 0  \/* beachhead: was forced on by an unguarded fuzz shim *\//' sysoptions.h

cp "$HERE/localoptions.h" localoptions.h

./configure --host=arm-buildroot-linux-gnueabi CC=arm-buildroot-linux-gnueabi-gcc \
  --disable-zlib --disable-lastlog --disable-utmp --disable-utmpx \
  --disable-wtmp --disable-wtmpx --disable-syslog \
  CFLAGS="-Os -ffunction-sections -fdata-sections" \
  LDFLAGS="-Wl,--gc-sections"

make clean >/dev/null 2>&1 || true
make PROGRAMS=dropbear MULTI=0
arm-buildroot-linux-gnueabi-strip dropbear
cp dropbear "$HERE/dropbear"
echo "built $HERE/dropbear: $(wc -c <"$HERE/dropbear") bytes"
echo "offers: $(strings "$HERE/dropbear" | grep -E '^(curve25519-sha256|aes128-ctr|hmac-sha2-256|ssh-ed25519)' | sort -u | tr '\n' ' ')"
echo "bignum symbols (want 0): $(arm-buildroot-linux-gnueabi-nm "$HERE/dropbear" 2>/dev/null | grep -c ' mp_')"
