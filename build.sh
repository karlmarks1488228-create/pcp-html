#!/bin/bash
set -e
mkdir -p app/src/main/java/pcp/workbench app/src/main/assets
cat > settings.gradle <<'EOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "pcp"
include ":app"
EOF
cat > build.gradle <<'EOF'
plugins { id 'com.android.application' version '8.5.2' apply false }
EOF
cat > app/build.gradle <<'EOF'
plugins { id 'com.android.application' }
android {
namespace 'pcp.workbench'
compileSdk 34
defaultConfig { applicationId "pcp.workbench"; minSdk 24; targetSdk 34; versionCode 1; versionName "1.0" }
signingConfigs { release { storeFile file("../key.jks"); storePassword "pcp12345"; keyAlias "pcp"; keyPassword "pcp12345" } }
buildTypes { release { signingConfig signingConfigs.release; minifyEnabled false } }
compileOptions { sourceCompatibility JavaVersion.VERSION_1_8; targetCompatibility JavaVersion.VERSION_1_8 }
}
EOF
cat > app/src/main/AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>
<application android:label="PCP Workbench" android:icon="@android:drawable/sym_def_app_icon" android:theme="@android:style/Theme.DeviceDefault.NoActionBar">
<activity android:name=".MainActivity" android:exported="true" android:configChanges="orientation|screenSize|keyboardHidden">
<intent-filter>
<action android:name="android.intent.action.MAIN"/>
<category android:name="android.intent.category.LAUNCHER"/>
</intent-filter>
</activity>
</application>
</manifest>
EOF
cat > app/src/main/java/pcp/workbench/MainActivity.java <<'EOF'
package pcp.workbench;
import android.app.Activity; import android.app.AlertDialog;
import android.content.ContentValues; import android.content.ClipData; import android.content.ClipboardManager; import android.content.Intent;
import android.net.Uri; import android.os.Build; import android.os.Bundle; import android.os.Environment;
import android.provider.MediaStore; import android.webkit.*; import android.widget.EditText; import android.widget.Toast;
import java.io.File; import java.io.FileOutputStream; import java.io.OutputStream; import java.nio.charset.StandardCharsets;
public class MainActivity extends Activity {
WebView w; ValueCallback<Uri[]> fc; static final int REQ = 1;
@Override protected void onCreate(Bundle b) {
super.onCreate(b);
w = new WebView(this); setContentView(w);
WebSettings s = w.getSettings();
s.setJavaScriptEnabled(true); s.setDomStorageEnabled(true);
s.setAllowFileAccess(true); s.setAllowContentAccess(true);
s.setUseWideViewPort(true); s.setLoadWithOverviewMode(true);
s.setMediaPlaybackRequiresUserGesture(false);
w.addJavascriptInterface(new Bridge(), "Android");
w.setWebViewClient(new WebViewClient());
w.setWebChromeClient(new WebChromeClient() {
@Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
fc = cb; try { startActivityForResult(p.createIntent(), REQ); } catch (Exception e) { fc = null; return false; } return true;
}
@Override public boolean onJsAlert(WebView v, String u, String m, JsResult r) {
new AlertDialog.Builder(MainActivity.this).setMessage(m).setPositiveButton("OK", (d, x) -> r.confirm()).setCancelable(false).show(); return true;
}
@Override public boolean onJsConfirm(WebView v, String u, String m, JsResult r) {
new AlertDialog.Builder(MainActivity.this).setMessage(m).setPositiveButton("OK", (d, x) -> r.confirm()).setNegativeButton("Cancel", (d, x) -> r.cancel()).setCancelable(false).show(); return true;
}
@Override public boolean onJsPrompt(WebView v, String u, String m, String d, JsPromptResult r) {
final EditText e = new EditText(MainActivity.this); e.setText(d);
new AlertDialog.Builder(MainActivity.this).setMessage(m).setView(e).setPositiveButton("OK", (di, x) -> r.confirm(e.getText().toString())).setNegativeButton("Cancel", (di, x) -> r.cancel()).setCancelable(false).show(); return true;
}
});
w.loadUrl("file:///android_asset/index.html");
}
@Override protected void onActivityResult(int rq, int rs, Intent d) {
if (rq == REQ && fc != null) { fc.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(rs, d)); fc = null; }
}
@Override public void onBackPressed() { if (w.canGoBack()) w.goBack(); else super.onBackPressed(); }
class Bridge {
@JavascriptInterface public void save(String name, String text) {
try {
byte[] b = text.getBytes(StandardCharsets.UTF_8);
if (Build.VERSION.SDK_INT >= 29) {
ContentValues cv = new ContentValues();
cv.put(MediaStore.Downloads.DISPLAY_NAME, name);
cv.put(MediaStore.Downloads.MIME_TYPE, "application/octet-stream");
Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
OutputStream o = getContentResolver().openOutputStream(u); o.write(b); o.close();
} else {
File f = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), name);
FileOutputStream o = new FileOutputStream(f); o.write(b); o.close();
}
runOnUiThread(() -> Toast.makeText(MainActivity.this, "Сохранено: " + name, Toast.LENGTH_LONG).show());
} catch (Exception e) {
runOnUiThread(() -> Toast.makeText(MainActivity.this, "Ошибка сохранения: " + e, Toast.LENGTH_LONG).show());
}
}
@JavascriptInterface public void copy(String t) {
ClipboardManager c = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
c.setPrimaryClip(ClipData.newPlainText("pcp", t));
runOnUiThread(() -> Toast.makeText(MainActivity.this, "Скопировано", Toast.LENGTH_SHORT).show());
}
}
}
EOF
cp pcp.html app/src/main/assets/index.html
cat >> app/src/main/assets/index.html <<'EOF'
<script>
if (window.Android) {
window.download = function (n, c, t) { Android.save(n, c); };
if (navigator.clipboard) { navigator.clipboard.writeText = function (t) { Android.copy(t); return Promise.resolve(); }; }
navigator.share = function (o) {
if (o && o.files && o.files[0]) { var f = o.files[0]; var r = new FileReader(); r.onload = function () { Android.save(f.name, r.result); }; r.readAsText(f); }
else if (o && o.text) { Android.copy(o.text); }
return Promise.resolve();
};
}
</script>
EOF
keytool -genkeypair -keystore key.jks -alias pcp -keyalg RSA -keysize 2048 -validity 10000 -storepass pcp12345 -keypass pcp12345 -dname "CN=PCP Workbench"
gradle :app:assembleRelease --no-daemon
