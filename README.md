# VSxxoid

VSxxoid is an independent Flutter-based Android code editor.

## Design direction

The workspace takes visual inspiration from mobile code editors such as Acode: compact top toolbar, document tabs, file explorer, editor surface, line-number gutter, and bottom tool panels. VSxxoid is implemented independently in Flutter; it does not embed or run Acode's application, editor runtime, plugin APIs, or internal functionality.

## Build

The Android APK is built from the Flutter application in `lib/` using GitHub Actions.

- Flutter app: `lib/main.dart`
- Package configuration: `pubspec.yaml`
- Android build workflow: `.github/workflows/android-apk.yml`

Push to `main` or manually run the **VSxxoid Flutter Android APK** workflow. The installable release APK is uploaded as the `vsxxoid-android-release` artifact.

## License

See `LICENSE` for this project's license. Third-party package licenses remain applicable to their respective dependencies.
