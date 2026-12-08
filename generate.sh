#!/usr/bin/env bash
# Android প্রজেক্ট তৈরি করে (BanglaIME ফোল্ডারে) এবং keyboard.html ভেতরে বসায়
set -e
R=BanglaIME
rm -rf $R
mkdir -p "$R/$(dirname settings.gradle.kts)"
cat > "$R/settings.gradle.kts" <<'EOF_0'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "BanglaIME"
include(":app")
EOF_0
mkdir -p "$R/$(dirname build.gradle.kts)"
cat > "$R/build.gradle.kts" <<'EOF_1'
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
EOF_1
mkdir -p "$R/$(dirname gradle.properties)"
cat > "$R/gradle.properties" <<'EOF_2'
org.gradle.jvmargs=-Xmx2g -Dfile.encoding=UTF-8
android.nonTransitiveRClass=true
EOF_2
mkdir -p "$R/$(dirname app/build.gradle.kts)"
cat > "$R/app/build.gradle.kts" <<'EOF_3'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "com.example.banglaime"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.example.banglaime"
        minSdk = 24
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}
EOF_3
mkdir -p "$R/$(dirname app/src/main/AndroidManifest.xml)"
cat > "$R/app/src/main/AndroidManifest.xml" <<'EOF_4'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:icon="@android:drawable/sym_def_app_icon"
        android:label="উল্টো বাংলা কিবোর্ড"
        android:theme="@android:style/Theme.Material.Light.DarkActionBar">

        <service
            android:name=".BanglaIME"
            android:label="উল্টো বাংলা কিবোর্ড"
            android:exported="true"
            android:permission="android.permission.BIND_INPUT_METHOD">
            <intent-filter><action android:name="android.view.InputMethod" /></intent-filter>
            <meta-data android:name="android.view.im" android:resource="@xml/method" />
        </service>

        <activity android:name=".SetupActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF_4
mkdir -p "$R/$(dirname app/src/main/res/xml/method.xml)"
cat > "$R/app/src/main/res/xml/method.xml" <<'EOF_5'
<?xml version="1.0" encoding="utf-8"?>
<input-method xmlns:android="http://schemas.android.com/apk/res/android"
    android:settingsActivity="com.example.banglaime.SetupActivity" />
EOF_5
mkdir -p "$R/$(dirname app/src/main/java/com/example/banglaime/BanglaIME.kt)"
cat > "$R/app/src/main/java/com/example/banglaime/BanglaIME.kt" <<'EOF_6'
package com.example.banglaime

import android.annotation.SuppressLint
import android.inputmethodservice.InputMethodService
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.webkit.JavascriptInterface
import android.webkit.WebView
import org.json.JSONObject
import kotlin.math.abs

class BanglaIME : InputMethodService() {
    private lateinit var web: WebView
    private val ui = Handler(Looper.getMainLooper())

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreateInputView(): View {
        web = WebView(this).apply {
            setBackgroundColor(0)
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            layoutParams = ViewGroup.LayoutParams(-1, (340 * resources.displayMetrics.density).toInt())
            addJavascriptInterface(Bridge(), "Android")
            loadUrl("file:///android_asset/keyboard.html")
        }
        return web
    }

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        val v = info.inputType and InputType.TYPE_MASK_VARIATION
        val pw = v == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
            v == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
            v == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
        web.evaluateJavascript("window.onStart&&onStart($pw)", null)
    }

    override fun onUpdateSelection(a: Int, b: Int, c: Int, d: Int, e: Int, f: Int) {
        super.onUpdateSelection(a, b, c, d, e, f)
        if (::web.isInitialized) web.post { web.evaluateJavascript("window.syncFromAndroid&&syncFromAndroid()", null) }
    }

    inner class Bridge {
        @JavascriptInterface fun edit(before: Int, after: Int, text: String) = ui.post {
            val ic = currentInputConnection ?: return@post
            ic.beginBatchEdit()
            if (before > 0 || after > 0) ic.deleteSurroundingText(before, after)
            if (text.isNotEmpty()) ic.commitText(text, 1)
            ic.endBatchEdit()
        }.let { }

        @JavascriptInterface fun move(d: Int) = ui.post {
            val ic = currentInputConnection ?: return@post
            val k = if (d < 0) KeyEvent.KEYCODE_DPAD_LEFT else KeyEvent.KEYCODE_DPAD_RIGHT
            repeat(abs(d)) {
                ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, k))
                ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, k))
            }
        }.let { }

        @JavascriptInterface fun enter() = ui.post {
            val ic = currentInputConnection ?: return@post
            val ei = currentInputEditorInfo
            val act = ei.imeOptions and EditorInfo.IME_MASK_ACTION
            val multi = ei.inputType and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0
            if (!multi && act != EditorInfo.IME_ACTION_NONE && act != EditorInfo.IME_ACTION_UNSPECIFIED)
                ic.performEditorAction(act)
            else {
                ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ENTER))
                ic.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_ENTER))
            }
        }.let { }

        @JavascriptInterface fun ctx(): String {
            val ic = currentInputConnection ?: return "{\"b\":\"\",\"a\":\"\"}"
            return JSONObject()
                .put("b", ic.getTextBeforeCursor(300, 0)?.toString() ?: "")
                .put("a", ic.getTextAfterCursor(300, 0)?.toString() ?: "").toString()
        }

        @JavascriptInterface fun resize(px: Int) = ui.post {
            web.layoutParams = web.layoutParams.apply { height = (px * resources.displayMetrics.density).toInt() }
            web.requestLayout()
        }.let { }

        @JavascriptInterface fun vibrate() = ui.post { web.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP) }.let { }
        @JavascriptInterface fun hide() = ui.post { requestHideSelf(0) }.let { }
        @JavascriptInterface fun picker() = ui.post {
            (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker()
        }.let { }
    }
}
EOF_6
mkdir -p "$R/$(dirname app/src/main/java/com/example/banglaime/SetupActivity.kt)"
cat > "$R/app/src/main/java/com/example/banglaime/SetupActivity.kt" <<'EOF_7'
package com.example.banglaime

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import android.widget.*

class SetupActivity : Activity() {
    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        val l = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(48, 96, 48, 48) }
        l.addView(TextView(this).apply { text = "উল্টো বাংলা কিবোর্ড\n১) চালু করুন  ২) বেছে নিন  ৩) নিচে টেস্ট করুন"; textSize = 18f })
        l.addView(Button(this).apply { text = "১) কিবোর্ড চালু করুন"
            setOnClickListener { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)) } })
        l.addView(Button(this).apply { text = "২) কিবোর্ড বেছে নিন"
            setOnClickListener { (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker() } })
        l.addView(EditText(this).apply { hint = "এখানে টেস্ট করুন" })
        setContentView(l)
    }
}
EOF_7
mkdir -p $R/app/src/main/assets
cp keyboard.html $R/app/src/main/assets/keyboard.html
echo "Project generated in $R"
