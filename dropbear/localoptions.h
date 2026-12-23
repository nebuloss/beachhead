/* Dropbear build options for the AX10 beachhead SSH server (our own, shipped in
 * the icons partition). Server-only, trimmed to the minimum modern secure set
 * so the binary carries no dead crypto:
 *
 *   KEX     curve25519-sha256
 *   cipher  aes128-ctr
 *   MAC     hmac-sha2-256
 *   hostkey/auth  ssh-ed25519 only
 *
 * Dropped: client, password auth, DSS, RSA, ECDSA, ECDH, SK security keys, all
 * Diffie-Hellman groups (so libtommath/bignum is gone entirely), 3DES, AES256,
 * CBC, Twofish, ChaCha, SHA1/SHA512 MACs, TCP/agent forwarding, MOTD.
 *
 * Result: 108 KB stripped, ~56 KB gzipped, zero bignum symbols. (ECC-off but
 * RSA-kept was 173 KB; keeping RSA drags in the whole big-integer library.)
 *
 * IMPORTANT: dropbear 2022.83 has an unguarded fuzzing shim in sysoptions.h
 * (`#define DROPBEAR_DSS 1`, the `#if DROPBEAR_FUZZ` wrapper is missing) that
 * force-enables DSS -- and thus bignum -- in every build, overriding this file.
 * build.sh neutralizes it; without that patch DSS=0 here has no effect.
 *
 * Clients must offer curve25519-sha256 + ssh-ed25519 (every modern OpenSSH
 * does). Authorized keys and the recovery key must be ed25519, not RSA.
 */
#define DROPBEAR_CLIENT 0
#define DROPBEAR_SVR_PASSWORD_AUTH 0
#define DROPBEAR_SVR_PUBKEY_AUTH 1
#define DROPBEAR_DSS 0
#define DROPBEAR_RSA 0
#define DROPBEAR_RSA_SHA1 0
#define DROPBEAR_ECDSA 0
#define DROPBEAR_ECDH 0
#define DROPBEAR_ED25519 1
#define DROPBEAR_SK_KEYS 0
#define DROPBEAR_CURVE25519 1
#define DROPBEAR_DH_GROUP1 0
#define DROPBEAR_DH_GROUP14_SHA1 0
#define DROPBEAR_DH_GROUP14_SHA256 0
#define DROPBEAR_DH_GROUP16 0
#define DROPBEAR_3DES 0
#define DROPBEAR_AES256 0
#define DROPBEAR_ENABLE_CBC_MODE 0
#define DROPBEAR_TWOFISH256 0
#define DROPBEAR_TWOFISH128 0
#define DROPBEAR_CHACHA20POLY1305 0
#define DROPBEAR_SHA1_HMAC 0
#define DROPBEAR_SHA2_512_HMAC 0
#define DROPBEAR_SVR_LOCALTCPFWD 0
#define DROPBEAR_SVR_REMOTETCPFWD 0
#define DROPBEAR_SVR_AGENTFWD 0
#define DO_MOTD 0
