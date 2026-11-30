# VSxxoid

VSxxoid is a mobile-first Flutter code workspace for Android.

## Version 0.2.0

- Open a project folder and browse files and subfolders in a hideable explorer.
- Create files and folders from the explorer; long-press entries for create, rename, and delete actions.
- Edit multiple files in tabs with line numbers and basic syntax colouring for HTML, CSS, JavaScript, TypeScript, Dart, Python, C++, and Java.
- Show lightweight word suggestions while typing.
- Save edits to files in the selected project.
- Run HTML files in an in-app WebView preview.
- Open a project-scoped console with pwd, ls, tree, cat, echo, clear, and help.
- Open the extension manager for the built-in language and theme packs.

## Important scope notes

The project console is intentionally restricted to project inspection commands; it is not an unrestricted Android shell. HTML is the only language with an integrated run/preview action in this version. Other languages require a runtime/compiler that is not bundled. Suggestions are lightweight local completions, not language-server IntelliSense. The extension manager currently toggles built-in packs; it is not yet a remote extension marketplace and does not install VS Code VSIX extensions.

Folder browsing uses the Android folder picker and filesystem access returned by the platform. Access to some cloud-backed or provider-specific folders may vary by Android document provider.

## Build APK with GitHub Actions

1. Open the repository Actions tab.
2. Select Android APK.
3. Wait for the workflow to finish successfully.
4. Download the vsxxoid-android-release artifact.
5. Extract the ZIP and install app-release.apk on Android.

The workflow runs Flutter analysis, widget tests, builds a release APK, and uploads the artifact.

## Local build

Install Flutter stable and Android SDK, then run:

    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release

APK output: build/app/outputs/flutter-apk/app-release.apk.

## License

MIT. See LICENSE.
