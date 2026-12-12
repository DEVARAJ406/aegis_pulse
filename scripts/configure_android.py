"""Configures the generated Android project for AegisPulse (com.aegispulse.zeroauth).

Patches AndroidManifest.xml and build.gradle(.kts) after `flutter create --platforms=android`,
enforcing:
- applicationId / namespace = com.aegispulse.zeroauth
- minSdk = 26, targetSdk = 35, compileSdk = 36
- Consistent JVM 17 target across all Android plugin subprojects (fixes tflite_flutter)
- R8 minification & ProGuard rules for TFLite and SQLCipher
- Uncompressed .tflite asset packaging
- ForegroundService (specialUse), AccessibilityService, UsageStats, Overlay, and Biometric permissions
- Zero INTERNET permission in release main manifest (100% offline guarantee)
"""

from __future__ import annotations

from pathlib import Path
import re


APP_ID = "com.aegispulse.zeroauth"

PERMISSIONS = [
    '<uses-permission android:name="android.permission.USE_BIOMETRIC"/>',
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>',
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE"/>',
    '<uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>',
    '<uses-permission android:name="android.permission.PACKAGE_USAGE_STATS" tools:ignore="ProtectedPermissions"/>',
    '<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS"/>',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
    '<uses-permission android:name="android.permission.QUERY_ALL_PACKAGES" tools:ignore="QueryAllPackagesPermission"/>',
]

SERVICE_DECLARATIONS = """        <service
            android:name=".AegisForegroundService"
            android:enabled="true"
            android:exported="false"
            android:foregroundServiceType="specialUse">
            <property
                android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"
                android:value="On-device continuous behavioral anti-snatch app protection" />
        </service>

        <service
            android:name=".AegisAccessibilityService"
            android:exported="false"
            android:label="AegisPulse Behavioral Timing Shield"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>
"""


def patch_manifest(manifest_path: Path) -> None:
    text = manifest_path.read_text(encoding="utf-8")

    # Ensure tools namespace exists
    if "xmlns:tools=" not in text:
        text = text.replace(
            'xmlns:android="http://schemas.android.com/apk/res/android"',
            'xmlns:android="http://schemas.android.com/apk/res/android"\n    xmlns:tools="http://schemas.android.com/tools"',
            1,
        )

    # Remove INTERNET from main manifest so release APK is 100% offline-capable
    text = re.sub(
        r'\s*<uses-permission\s+android:name="android\.permission\.INTERNET"\s*/>',
        "",
        text,
    )

    text = re.sub(r'android:label="[^"]*"', 'android:label="AegisPulse"', text, count=1)

    for perm in PERMISSIONS:
        perm_name = re.search(r'android:name="([^"]+)"', perm).group(1)
        if perm_name not in text:
            text = text.replace("<application", f"    {perm}\n\n    <application", 1)

    if "AegisForegroundService" not in text:
        text = text.replace("</application>", f"{SERVICE_DECLARATIONS}    </application>", 1)

    manifest_path.write_text(text, encoding="utf-8")


def patch_app_gradle_kts(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    text = re.sub(r'namespace\s*=\s*"[^"]*"', f'namespace = "{APP_ID}"', text)
    text = re.sub(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{APP_ID}"', text)
    text = re.sub(r"compileSdk\s*=\s*[^\n]+", "compileSdk = 36", text)
    text = re.sub(r"minSdk\s*=\s*[^\n]+", "minSdk = 26", text)
    text = re.sub(r"targetSdk\s*=\s*[^\n]+", "targetSdk = 35", text)

    if "noCompress" not in text:
        text = text.replace(
            "android {",
            'android {\n    androidResources {\n        noCompress += listOf("tflite")\n    }',
            1,
        )

    if "proguard-rules.pro" not in text:
        text = re.sub(
            r"(release\s*\{)",
            'release {\n            isMinifyEnabled = true\n            isShrinkResources = true\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
            text,
            count=1,
        )

    path.write_text(text, encoding="utf-8")


def patch_app_gradle_groovy(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    text = re.sub(r'namespace\s+["\'][^"\']*["\']', f'namespace "{APP_ID}"', text)
    text = re.sub(r'applicationId\s+["\'][^"\']*["\']', f'applicationId "{APP_ID}"', text)
    text = re.sub(r"compileSdkVersion\s+[^\n]+", "compileSdkVersion 36", text)
    text = re.sub(r"compileSdk\s*=?\s*[^\n]+", "compileSdk 36", text)
    text = re.sub(r"minSdkVersion\s+[^\n]+", "minSdkVersion 26", text)
    text = re.sub(r"minSdk\s*=?\s*[^\n]+", "minSdk 26", text)
    text = re.sub(r"targetSdkVersion\s+[^\n]+", "targetSdkVersion 35", text)
    text = re.sub(r"targetSdk\s*=?\s*[^\n]+", "targetSdk 35", text)

    if "noCompress" not in text:
        text = text.replace(
            "android {",
            'android {\n    aaptOptions {\n        noCompress "tflite"\n    }',
            1,
        )

    if "proguard-rules.pro" not in text:
        text = re.sub(
            r"(release\s*\{)",
            'release {\n            minifyEnabled true\n            shrinkResources true\n            proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"',
            text,
            count=1,
        )

    path.write_text(text, encoding="utf-8")


def patch_root_gradle_kts(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    if "AEGIS_JVM_17_ALIGN" in text:
        return

    align_block = """// AEGIS_JVM_17_ALIGN
subprojects {
    afterEvaluate {
        val androidExt = extensions.findByName("android")
        if (androidExt != null) {
            try {
                val compileOptions = androidExt.javaClass.getMethod("getCompileOptions").invoke(androidExt)
                compileOptions.javaClass.getMethod("setSourceCompatibility", JavaVersion::class.java)
                    .invoke(compileOptions, JavaVersion.VERSION_17)
                compileOptions.javaClass.getMethod("setTargetCompatibility", JavaVersion::class.java)
                    .invoke(compileOptions, JavaVersion.VERSION_17)
            } catch (_: Exception) {}
        }
        tasks.withType(org.gradle.api.tasks.compile.JavaCompile::class.java).configureEach {
            sourceCompatibility = "17"
            targetCompatibility = "17"
        }
        tasks.configureEach {
            if (javaClass.name.contains("KotlinCompile")) {
                try {
                    val opts = javaClass.getMethod("getKotlinOptions").invoke(this)
                    opts.javaClass.getMethod("setJvmTarget", String::class.java).invoke(opts, "17")
                } catch (_: Exception) {}
            }
        }
    }
}

"""
    marker = 'project.evaluationDependsOn(":app")'
    if marker in text:
        idx = text.rfind("subprojects", 0, text.find(marker))
        if idx != -1:
            text = text[:idx] + align_block + text[idx:]
        else:
            text = align_block + text
    else:
        text += "\n" + align_block
    path.write_text(text, encoding="utf-8")


def patch_root_gradle_groovy(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    if "AEGIS_JVM_17_ALIGN" in text:
        return

    align_block = """// AEGIS_JVM_17_ALIGN
subprojects {
    afterEvaluate { proj ->
        if (proj.hasProperty("android")) {
            proj.android.compileOptions {
                sourceCompatibility JavaVersion.VERSION_17
                targetCompatibility JavaVersion.VERSION_17
            }
        }
        proj.tasks.withType(JavaCompile).configureEach {
            sourceCompatibility = "17"
            targetCompatibility = "17"
        }
        proj.tasks.configureEach { task ->
            if (task.class.name.contains("KotlinCompile")) {
                try {
                    task.kotlinOptions.jvmTarget = "17"
                } catch (ignored) {}
            }
        }
    }
}

"""
    marker = "evaluationDependsOn(':app')"
    if marker in text:
        idx = text.rfind("subprojects", 0, text.find(marker))
        if idx != -1:
            text = text[:idx] + align_block + text[idx:]
        else:
            text = align_block + text
    else:
        text += "\n" + align_block
    path.write_text(text, encoding="utf-8")


def patch_gradle_properties(path: Path) -> None:
    text = path.read_text(encoding="utf-8") if path.exists() else ""
    if "android.uniquePackageNames" not in text:
        if text and not text.endswith("\n"):
            text += "\n"
        text += "android.uniquePackageNames=false\n"
        path.write_text(text, encoding="utf-8")


def cleanup_boilerplate_kotlin(kotlin_root: Path) -> None:
    for stray in kotlin_root.rglob("MainActivity.kt"):
        if "com\\aegispulse\\zeroauth" not in str(stray) and "com/aegispulse/zeroauth" not in str(stray):
            stray.unlink()


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    android_dir = root / "android"
    manifest = android_dir / "app" / "src" / "main" / "AndroidManifest.xml"
    if manifest.exists():
        patch_manifest(manifest)

    kts = android_dir / "app" / "build.gradle.kts"
    groovy = android_dir / "app" / "build.gradle"
    if kts.exists():
        patch_app_gradle_kts(kts)
    elif groovy.exists():
        patch_app_gradle_groovy(groovy)

    root_kts = android_dir / "build.gradle.kts"
    root_groovy = android_dir / "build.gradle"
    if root_kts.exists():
        patch_root_gradle_kts(root_kts)
    elif root_groovy.exists():
        patch_root_gradle_groovy(root_groovy)

    patch_gradle_properties(android_dir / "gradle.properties")

    kotlin_dir = android_dir / "app" / "src" / "main" / "kotlin"
    if kotlin_dir.exists():
        cleanup_boilerplate_kotlin(kotlin_dir)

    print("Configured Android project for AegisPulse (com.aegispulse.zeroauth).")


if __name__ == "__main__":
    main()
