# Network security audit, December 2026

Scope: `android/app/src/main/res/xml/network_security_config.xml` (release) and
`android/app/src/debug/res/xml/network_security_config.xml` (debug), the APK
signer check in `.github/workflows/release-android.yml`, and certificate
pinning. Read-only. No signing material was opened.

## Findings

- **Release has no cleartext.** `base-config cleartextTrafficPermitted="false"`
  with no `domain-config` overrides. Every release request is HTTPS.
- **Debug allows cleartext to one host only.** The debug overlay permits plain
  HTTP to `10.0.2.2` (the Android emulator's host loopback). Debug builds are
  not shipped, and the base config stays strict.
- **No certificate pinning.** A grep of `lib/` finds no SPKI pins and no
  `badCertificateCallback`. The only "pin" matches are the app's PIN lock.
  Nothing to rotate today.
- **The APK signer check is sound.** `release-android.yml` runs `apksigner verify
  --print-certs`, fails when that command fails or no `certificate DN:` line is
  printed, and refuses a debug-signed APK (`Android Debug`). The grep reads a
  file, not a pipe, so a failing grep cannot fail open.

## Pinning trade-off (decision, not implemented)

If pinning is added later, pin the **SPKI of the key**, not the leaf certificate.
Caddy renews the leaf about every 60 to 90 days. A leaf pin breaks the app at
each renewal, and an APK cannot be fixed server-side. An SPKI pin survives
renewal only while the key pair is reused. Caddy reuses the account and
certificate keys by default, but that is not guaranteed across a key rotation
or a host rebuild.

Recommendation: **do not pin yet.** Add a second (backup) SPKI pin before
the first pin ships, and ship the app update before any server key rotation.
Revisit when the VPS key-rotation procedure is written down.

## Follow-ups

- None blocking. Re-run this audit before adding any `domain-config`.
