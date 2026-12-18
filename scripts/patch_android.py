"""Adds the Android permissions and settings this app needs.

Run from the project folder AFTER `flutter create` has made the android/ folder.
Safe to run twice.
"""
import pathlib
import re
import sys

PERMISSIONS = [
    "INTERNET",
    "ACCESS_NETWORK_STATE",
    "CHANGE_NETWORK_STATE",
    "MODIFY_AUDIO_SETTINGS",
    "RECORD_AUDIO",
    "BLUETOOTH",
    "BLUETOOTH_CONNECT",
    "ACCESS_FINE_LOCATION",
    "ACCESS_COARSE_LOCATION",
    "ACCESS_BACKGROUND_LOCATION",
    "FOREGROUND_SERVICE",
    "FOREGROUND_SERVICE_LOCATION",
    "FOREGROUND_SERVICE_MICROPHONE",
    "POST_NOTIFICATIONS",
    "WAKE_LOCK",
    "VIBRATE",
    "USE_FULL_SCREEN_INTENT",
    "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
]


def patch_manifest(path: pathlib.Path) -> None:
    text = path.read_text()
    lines = []
    for name in PERMISSIONS:
        marker = 'android.permission.%s"' % name
        if marker not in text:
            lines.append(
                '    <uses-permission android:name="android.permission.%s"/>\n' % name
            )
    if lines and "<application" in text:
        text = text.replace("<application", "".join(lines) + "    <application", 1)
    text = re.sub(r'android:label="[^"]*"', 'android:label="PinTalk"', text, count=1)
    if "MicService" not in text:
        service = (
            '        <service android:name=".MicService" android:exported="false"\n'
            '            android:foregroundServiceType="microphone"/>\n'
        )
        text = text.replace("</application>", service + "    </application>", 1)
    path.write_text(text)


def patch_gradle(path: pathlib.Path) -> bool:
    text = path.read_text()
    new = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 24", text)
    new = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 24", new)
    if new != text:
        path.write_text(new)
        return True
    return False


def install_kotlin(root: pathlib.Path) -> bool:
    """Replaces MainActivity and adds MicService (lock-screen talk)."""
    kotlin = root / "android/app/src/main/kotlin/app/circles/talkloc"
    if not kotlin.exists():
        print("Kotlin folder not found: " + str(kotlin), file=sys.stderr)
        return False
    for name in ("MainActivity.kt", "MicService.kt"):
        source = root / "scripts/native" / name
        (kotlin / name).write_text(source.read_text())
    print("MainActivity.kt and MicService.kt installed.")
    return True


def write_firebase_strings(root: pathlib.Path) -> None:
    """Lets Android start Firebase by itself when a call message arrives and the app is closed."""
    res = root / "android/app/src/main/res/values"
    res.mkdir(parents=True, exist_ok=True)
    (res / "firebase_strings.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <string name="google_app_id" translatable="false">1:394563398586:android:7e62c3cb4f6e57f5e8cb83</string>\n'
        '    <string name="gcm_defaultSenderId" translatable="false">394563398586</string>\n'
        '    <string name="google_api_key" translatable="false">AIzaSyCCRU01sdsng-dJy2Z65BqIk9y0KarSQsY</string>\n'
        '    <string name="google_crash_reporting_api_key" translatable="false">AIzaSyCCRU01sdsng-dJy2Z65BqIk9y0KarSQsY</string>\n'
        '    <string name="project_id" translatable="false">pintalk-264bb</string>\n'
        '    <string name="google_storage_bucket" translatable="false">pintalk-264bb.firebasestorage.app</string>\n'
        "</resources>\n"
    )
    print("firebase_strings.xml written.")


def disable_lint_vital(root: pathlib.Path) -> None:
    """Some plugins crash the release lint check (a lint bug, not our code)."""
    kts = root / "android/build.gradle.kts"
    groovy = root / "android/build.gradle"
    if kts.exists():
        text = kts.read_text()
        if "lintVital" not in text:
            text += (
                "\nsubprojects {\n"
                "    tasks.configureEach {\n"
                '        if (name.startsWith("lintVital")) { enabled = false }\n'
                "    }\n"
                "}\n"
            )
            kts.write_text(text)
            print("lintVital disabled (kts).")
    elif groovy.exists():
        text = groovy.read_text()
        if "lintVital" not in text:
            text += (
                "\nsubprojects {\n"
                "    tasks.configureEach { task ->\n"
                "        if (task.name.startsWith('lintVital')) { task.enabled = false }\n"
                "    }\n"
                "}\n"
            )
            groovy.write_text(text)
            print("lintVital disabled (groovy).")
    else:
        print("No root gradle file found for the lint change.")


def main() -> int:
    root = pathlib.Path(".")
    manifest = root / "android/app/src/main/AndroidManifest.xml"
    if not manifest.exists():
        print("AndroidManifest.xml not found. Did flutter create run?", file=sys.stderr)
        return 1
    patch_manifest(manifest)
    print("Manifest patched.")
    disable_lint_vital(root)
    write_firebase_strings(root)
    if not install_kotlin(root):
        return 1

    changed = False
    for name in ("android/app/build.gradle.kts", "android/app/build.gradle"):
        gradle = root / name
        if gradle.exists():
            changed = patch_gradle(gradle) or changed
    print("minSdk set to 24." if changed else "minSdk line not changed (check build.gradle).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
