# Temporary signing key (public)

`dust-temp.keystore` signs the Android APKs that GitHub Actions publishes, until a permanent key is chosen.

- Alias `dust-temp`, password `dust-temp-public` (store and key), PKCS12, RSA 4096, valid until 2054.
- Certificate SHA-256: `ffb53d508982095bf32e1339c166d42655ba18368049f815ee28184f6c6282e7`
  (`.github/workflows/android-release.yml` checks every signed APK against it).

**This key is public**: anyone can read it here and sign an APK that Android accepts as an update of
Dust and Steel. The in-game updater is still safe (it installs only a file whose SHA-256 matches the
official GitHub release), but an APK from anywhere else is not proven to be ours. Use it only as a stopgap.

Android lets an app be updated only by an APK signed with the same key. Builds signed earlier with another
key (1.11.0) cannot be updated to these: uninstall once, then install. The same happens again when this key
is replaced by a permanent one.

From 1.24.0 the game sees this before the installer: when a downloaded update is signed with another key,
it copies the progress to `Documents/DustAndSteel`, puts the APK in `Download`, explains the reinstall and
restores the progress on the first start of the new install (see the main README, 1.24.0).

`.gdignore` keeps this folder out of every Godot export.
