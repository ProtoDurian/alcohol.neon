# Expo builds with Bun

The root flake pins Bun 1.4.5 and the Android SDK. Run these commands from the repository root.

- Checks `nix develop .#expo -c ./scripts/ci/expo.sh checks`
- Android `nix develop .#expo-android -c ./scripts/ci/expo.sh android`
- iOS on macOS with Xcode `nix develop .#expo-ios -c ./scripts/ci/expo.sh ios`

Bun installs the locked dependencies, runs the checks and invokes Expo through `bunx --bun`.
The app runs on Hermes.

Gradle and CocoaPods call `node` by name. Nix provides that command through
`scripts/wrapper.sh`, which runs Bun and inserts a spare argument after
`-e CODE`, `--eval CODE`, `-p CODE` or `--print CODE`. Bun 1.4.5 drops that argument.
The React Native and Hermes podspecs use `-p` to resolve React Native from
the directory passed as `process.argv[1]`.

The CI script removes other directories containing `node` from PATH and
checks that the shim reports Bun 1.4.5 before installing dependencies.
The iOS build also sets `NODE_BINARY` in `ios/.xcode.env` for Xcode.

Android builds a release APK for arm64-v8a with a disposable debug key.
The iOS job attempts an unsigned Release build for a generic device.
Generated native projects and keys stay local.
