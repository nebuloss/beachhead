# Beachhead dropbear — our own SSH server for the AX10

A trimmed, self-contained [dropbear](https://matt.ucc.asn.au/dropbear/) 2022.83
built to ship inside the 128 KB `icons` persistence partition. It's *our own*
binary (auditable, minimal) rather than the device's TP-Link-patched one, and it
links only the device's existing glibc 2.26 / libutil / libcrypt dynamically —
so the binary is just dropbear's own code.

## Size

| Build | stripped | gzipped | notes |
|---|---|---|---|
| stock server | ~200 KB | ~104 KB | everything on |
| ECC-off, RSA kept | 173 KB | 90 KB | still drags in libtommath via RSA/DH |
| **ed25519-only (this)** | **108 KB** | **56 KB** | zero bignum symbols |

The jump from 173→108 KB comes from dropping RSA + all Diffie-Hellman groups so
the big-integer library (libtommath) is never linked, plus `-ffunction-sections`
/ `--gc-sections` dead-code elimination.

## What it offers

- KEX `curve25519-sha256`, cipher `aes128-ctr`, MAC `hmac-sha2-256`
- host key + pubkey auth: **ssh-ed25519 only** (no RSA)

So authorized keys and the recovery key must be **ed25519**, and clients must
offer curve25519 — every modern OpenSSH does.

## The upstream bug worth knowing

dropbear 2022.83's `sysoptions.h` has a fuzzing shim —

```c
/* Fuzzing expects all key types to be enabled */
#if defined(DROPBEAR_DSS)
#undef DROPBEAR_DSS
#endif
#define DROPBEAR_DSS 1
```

— whose `#if DROPBEAR_FUZZ` wrapper is **missing**, so it force-enables DSS (and
therefore bignum) in *every* build, silently overriding `localoptions.h`.
`build.sh` neutralizes that line; without the fix, disabling DSS has no effect
and the binary stays ~155 KB.

## Build (on the build host, not dev-code)

```sh
sh build.sh [TOOLCHAIN_DIR] [VERSION]   # default: ~/x-tools/armv5-...2018.02-1, 2022.83
```

Produces `./dropbear`. See `localoptions.h` for the exact feature set.

## Run (how the boot payload launches it)

```sh
/tmp/ax10db -R -p <mgmt-ip>:20002        # -R lazily makes an ed25519 host key
```

Bind the **explicit** mgmt IP — `0.0.0.0` resolves to loopback on this unit
(a getaddrinfo quirk). Key auth reads `~/.ssh/authorized_keys`; since `/root` is
read-only squashfs, the payload runs it as a uid-0 user with a tmpfs home whose
shell is listed in `/etc/shells`. See `../payload/00-zzpatch.tmpl`.
