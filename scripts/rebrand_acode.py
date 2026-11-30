#!/usr/bin/env python3
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "acode-core"

package_path = root / "package.json"
package = json.loads(package_path.read_text())
package["displayName"] = "VSxxoid"
package["androidPackageId"] = "dev.anup.vsxxoid"
package["appleAppId"] = "dev.anup.vsxxoid"
package["name"] = "vsxxoid"
package_path.write_text(json.dumps(package, indent=2) + "\n")

config_path = root / "dev/config.js"
config = config_path.read_text()
old = 'const ID_PAID = "com.foxdebug.acode";'
if old not in config:
    raise SystemExit("Acode config changed: paid package identifier patch not found")
config_path.write_text(config.replace(old, 'const ID_PAID = "dev.anup.vsxxoid";', 1))

gradle_path = root / "platforms/android/app/build.gradle.kts"
gradle = gradle_path.read_text()
old_map = '"com.foxdebug.acode" to "paid"'
old_id = 'applicationId = "com.foxdebug.acode"'
if old_map not in gradle or old_id not in gradle:
    raise SystemExit("Acode Android Gradle configuration changed; refusing partial rebrand")
gradle = gradle.replace(old_map, '"dev.anup.vsxxoid" to "paid"', 1)
gradle = gradle.replace(old_id, 'applicationId = "dev.anup.vsxxoid"', 1)
gradle_path.write_text(gradle)

logo = root / "src/res/logo.svg"
logo.write_text("""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
<rect width="512" height="512" rx="104" fill="#151b2b"/>
<path d="M105 142 220 370h52L387 142h-66l-75 154-76-154z" fill="#55a7ff"/>
<path d="m214 365 42 64 43-64h-85z" fill="#8bd5ff"/>
</svg>
""")

foreground = root / "platforms/android/app/src/main/res/drawable/ic_launcher_foreground.xml"
foreground.write_text("""<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:pathData="M25,28 L48,76 L58,76 L83,28"
        android:strokeColor="#55A7FF" android:strokeWidth="9"
        android:strokeLineCap="round" android:strokeLineJoin="round"
        android:fillColor="#00000000"/>
    <path android:pathData="M45,75 L54,90 L64,75"
        android:fillColor="#8BD5FF"/>
</vector>
""")

background = root / "platforms/android/app/src/main/res/drawable/ic_launcher_background.xml"
background.write_text("""<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#151B2B" android:pathData="M0,0h108v108h-108z"/>
</vector>
""")

print("VSxxoid branding and Android application ID configured.")
