# VSxxoid

A focused code workspace for Android, built with Flutter and Dart.

This first release focuses on opening, editing, and exporting source files with a compact, low-distraction interface.

## Current features

- Open text and source files through Android's system file picker.
- Edit documents in a monospace workspace with line numbers.
- Keep multiple documents open in tabs.
- Find the next matching text in the current document.
- Export the current document through Android's save dialog.
- Dark interface with a compact status bar.

## Build an Android APK

A GitHub Actions workflow is included in the workflows folder.

1. Open the Actions tab in this repository.
2. Select Android APK.
3. Run the workflow manually, or push a commit to main.
4. Wait for the job to finish.
5. Download the vsxxoid-android-release artifact from the completed run.

The workflow generates Android project files, resolves Flutter packages, runs static analysis and widget tests, then builds a release APK.

## Build locally

Install Flutter stable and the Android SDK, then run:

    flutter create --platforms=android --org dev.vsxxoid .
    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release

The APK is written to build/app/outputs/flutter-apk/app-release.apk.

## Scope

This is an early editor release, not a full VS Code replacement. It currently provides plain-text editing. Syntax-aware editing, language-server completion, integrated shell, debugging, project-folder browsing, and Git operations are not implemented yet. Export uses Android's system save flow and does not silently overwrite the source file.

## License

MIT. See LICENSE.
