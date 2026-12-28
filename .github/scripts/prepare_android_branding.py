#!/usr/bin/env python3
from pathlib import Path
import os
import sys

import subprocess

if len(sys.argv) != 3:
    raise SystemExit("usage: prepare_android_branding.py <package_name> <label>")

package_name = sys.argv[1].strip()
label = sys.argv[2].strip()

# Always restore and validate the canonical Express PNG before any Android or
# QA build consumes it. The release workflow already does this explicitly,
# while the x86_64 QA scaffold reaches this helper directly.
restore_script = Path(".github/scripts/restore_branding_asset.py")
if not restore_script.exists():
    raise SystemExit(f"Missing branding restore helper: {restore_script}")
subprocess.run([sys.executable, str(restore_script)], check=True)

manifest = Path("android/app/src/main/AndroidManifest.xml")
if not manifest.exists():
    raise SystemExit("AndroidManifest.xml not found")

text = manifest.read_text()

# Explicitly strip Google Advertising ID even if another transitive library
# attempts to add the permission during Android's manifest merge.
if 'xmlns:tools=' not in text:
    text = text.replace(
        '<manifest', '<manifest xmlns:tools="http://schemas.android.com/tools"', 1
    )
ad_id_removal = (
    '    <uses-permission android:name="com.google.android.gms.permission.AD_ID"'
    ' tools:node="remove" />\n'
)
if 'com.google.android.gms.permission.AD_ID' not in text:
    text = text.replace('<application', ad_id_removal + '    <application', 1)

# Keep the generated Flutter application but harden the Android container.
if 'android:allowBackup=' not in text:
    text = text.replace(
        '<application\n',
        '<application\n'
        '        android:allowBackup="false"\n'
        '        android:usesCleartextTraffic="false"\n',
        1,
    )

# Launcher icons are generated from assets/branding/express_app_icon.png
# by flutter_launcher_icons in the Android build workflow.

# Android notification *small icons* must be white monochrome masks.
# The official Express logo has a blue square, speed lines and a white wing.
# Reconstruct its recognizable silhouette rather than using a generic car.
# The transparent wing is cut out using evenOdd; Android will tint the mask.
drawable_dir = Path("android/app/src/main/res/drawable")
drawable_dir.mkdir(parents=True, exist_ok=True)
(drawable_dir / "ic_stat_express.xml").write_text(
    """<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:fillType="evenOdd"
        android:pathData="M9.2,7.2 L18.8,7.2 L18.8,16.8 L9.2,16.8 Z
                          M9.2,8.6 L10.7,8.6
                          C12.2,8.6 12.9,9.2 13.7,10.3
                          L15.4,12.6
                          C15.9,13.2 16.3,13.5 17.0,13.6
                          L17.4,13.6
                          C18.1,13.6 18.1,14.6 17.4,14.6
                          L13.7,14.6
                          C13.1,14.6 12.8,14.2 12.8,13.8
                          L11.1,13.8
                          C10.4,13.8 10.4,12.8 11.1,12.8
                          L11.4,12.8
                          C10.2,12.5 9.6,11.2 9.2,10.5 Z"/>
    <path
        android:fillColor="#FFFFFFFF"
        android:strokeColor="#FFFFFFFF"
        android:strokeWidth="0.5"
        android:strokeLineCap="round"
        android:pathData="M4.6,9.8 L10.7,9.8
                          M6.3,11.3 L12.2,11.3"/>
</vector>
"""
)

# Foreground notifications are allowed a full-colour large icon. Use the
# SHA-verified official logo (NOT the monochrome small-icon mask).
import shutil
large_icon_dir = Path("android/app/src/main/res/drawable-nodpi")
large_icon_dir.mkdir(parents=True, exist_ok=True)
shutil.copyfile(
    "assets/branding/express_app_icon.png",
    large_icon_dir / "ic_express_notification_large.png",
)

values_dir = Path("android/app/src/main/res/values")
values_dir.mkdir(parents=True, exist_ok=True)
(values_dir / "express_notification_colors.xml").write_text(
    """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="express_notification_blue">#0B57D0</color>
</resources>
"""
)

# Arranque directo: la ventana de Android queda blanca y sin ícono, también en
# modo oscuro, hasta que la app dibuja su propio splash (lib/express_splash.dart).
# Solo cambia LaunchTheme; NormalTheme sigue el tema del teléfono.
res_dir = values_dir.parent
for folder in ("values", "values-night"):
    styles = res_dir / folder / "styles.xml"
    style_text = styles.read_text()
    if "@drawable/launch_background" not in style_text:
        raise SystemExit(f"LaunchTheme background not found: {styles}")
    styles.write_text(
        style_text.replace("@drawable/launch_background", "@android:color/white")
    )
    v31_dir = res_dir / f"{folder}-v31"
    v31_dir.mkdir(parents=True, exist_ok=True)
    (v31_dir / "styles.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">@android:color/white</item>
        <item name="android:windowSplashScreenBackground">@android:color/white</item>
        <item name="android:windowSplashScreenAnimatedIcon">@android:color/transparent</item>
        <item name="android:windowLightStatusBar">true</item>
    </style>
</resources>
"""
    )

# Express intentionally has no advertising SDK or Google Advertising ID.
# This release must never insert any AdMob manifest metadata.
if 'com.google.android.gms.ads.APPLICATION_ID' in text:
    raise SystemExit("Advertising SDK manifest metadata is not allowed in Express")

# Keep the full-colour notification logo visible to Android resource
# shrinking/optimization. Dart references it by a string resource name, so
# a static manifest reference prevents aggressive shrinkers removing the PNG.
if 'com.express.notification.large_icon' not in text:
    marker = '    </application>'
    metadata = '''        <meta-data
            android:name="com.express.notification.large_icon"
            android:resource="@drawable/ic_express_notification_large" />
    </application>'''
    if marker not in text:
        raise SystemExit("Android application anchor not found for logo")
    text = text.replace(marker, metadata, 1)

# Firebase uses these resources for background notifications. Local
# notifications reference the same drawable from Dart.
if 'com.google.firebase.messaging.default_notification_icon' not in text:
    marker = '    </application>'
    metadata = '''        <meta-data
            android:name="com.google.firebase.messaging.default_notification_icon"
            android:resource="@drawable/ic_stat_express" />
        <meta-data
            android:name="com.google.firebase.messaging.default_notification_color"
            android:resource="@color/express_notification_blue" />
    </application>'''
    if marker not in text:
        raise SystemExit("Android application anchor not found")
    text = text.replace(marker, metadata, 1)


# OAuth callback back into the installed app.
if f'android:scheme="{package_name}"' not in text:
    marker = '            </intent-filter>\n        </activity>'
    deep_link = f'''            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data
                    android:scheme="{package_name}"
                    android:host="login-callback" />
            </intent-filter>
        </activity>'''
    if marker not in text:
        raise SystemExit("MainActivity intent-filter anchor not found")
    text = text.replace(marker, deep_link, 1)

# Express funciona solo en vertical, también en la pantalla de arranque.
if '<activity\n            android:screenOrientation="portrait"' not in text:
    marker = '<activity\n            android:name=".MainActivity"'
    if marker not in text:
        raise SystemExit("MainActivity anchor not found for portrait lock")
    text = text.replace(
        marker,
        '<activity\n            android:screenOrientation="portrait"\n'
        '            android:name=".MainActivity"',
        1,
    )

# Los enlaces los atiende app_links: Flutter no debe tratarlos como pantallas.
if "flutter_deeplinking_enabled" not in text:
    marker = '        </activity>'
    if marker not in text:
        raise SystemExit("MainActivity anchor not found for deep linking")
    text = text.replace(marker, '''            <meta-data
                android:name="flutter_deeplinking_enabled"
                android:value="false" />
        </activity>''', 1)

manifest.write_text(text)

print(f"Express Android branding ready for {package_name} ({label})")
