# Retired Android signing certificate

The old signing key was public. Its certificate fingerprint is
`ffb53d508982095bf32e1339c166d42655ba18368049f815ee28184f6c6282e7` (SHA-256).
Historical commits and copies still contain the key. Treat all copies as compromised.
The APK under `tools/fixtures` is a small regression fixture with this certificate and contains no keystore.

For new builds follow [the signing guide](../../docs/ANDROID_SIGNING.md).
