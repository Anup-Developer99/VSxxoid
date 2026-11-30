# VSxxoid

VSxxoid is an Android code editor based on the upstream Acode open-source project, rebranded and packaged under the VSxxoid application ID.

## Source architecture

- `acode-core/` is a pinned Git submodule of [Acode](https://github.com/Acode-Foundation/Acode).
- The upstream frontend, CodeMirror editor, native Android runtime, file manager, terminal, and plugin system are retained rather than reimplemented as a mock Flutter interface.
- `scripts/rebrand_acode.py` changes the display name, Android application ID, splash mark, and launcher icon during CI.
- The upstream MIT license and notices remain in `acode-core/license.txt` and `acode-core/licenses/`.

## Build

Git clone with submodules enabled:

```bash
git clone --recurse-submodules https://github.com/Anup-Developer99/VSxxoid.git
```

The GitHub Actions workflow installs Bun and Java 21, prepares the VSxxoid branding, installs frontend dependencies, and builds the Android release APK.

The APK is published as the `VSxxoid-Acode-based-Android-APK` workflow artifact.
