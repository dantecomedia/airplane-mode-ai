package com.airplanemodeai.app;

import android.Manifest;
import android.app.Activity;
import android.app.ActivityManager;
import android.content.Intent;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.PowerManager;
import android.provider.OpenableColumns;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.graphics.Insets;
import android.os.StatFs;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.webkit.JavascriptInterface;
import android.widget.FrameLayout;
import android.webkit.WebSettings;
import android.webkit.WebView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.Arrays;

public class MainActivity extends Activity {
    private static final int REQ_IMPORT = 42;
    private static final int BG = 0xFF0E1014;
    private static volatile boolean cancelDownload = false;
    private static volatile String downloading = "";
    private WebView web;
    private SharedPreferences prefs;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences("settings", MODE_PRIVATE);
        if (Build.VERSION.SDK_INT >= 33) requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 1);

        getWindow().setStatusBarColor(BG);
        getWindow().setNavigationBarColor(BG);
        getWindow().getDecorView().setBackgroundColor(BG);

        web = new WebView(this);
        web.setBackgroundColor(BG);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        web.setHorizontalScrollBarEnabled(false);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        // Fit the page to the screen width; never lay out wider than the device.
        s.setUseWideViewPort(true);
        s.setLoadWithOverviewMode(true);
        s.setSupportZoom(false);
        s.setBuiltInZoomControls(false);
        // Respect the system font size, but cap it so large-font settings don't break the layout.
        int zoom = Math.round(getResources().getConfiguration().fontScale * 100);
        s.setTextZoom(Math.max(85, Math.min(zoom, 115)));
        web.addJavascriptInterface(new Bridge(), "Native");

        // Android 15+ draws edge-to-edge: pad the page by the status/navigation bars and keyboard.
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(BG);
        root.addView(web, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            Insets bars = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            v.setPadding(bars.left, bars.top, bars.right, bars.bottom);
            return WindowInsets.CONSUMED;
        });
        setContentView(root);
        // Serve the UI with the engine's origin so the page can call the local API same-origin.
        web.loadDataWithBaseURL("http://127.0.0.1:" + EngineService.PORT + "/",
                readAsset("index.html"), "text/html", "utf-8", null);
    }

    @Override
    public void onBackPressed() {
        web.evaluateJavascript("window.onBack && window.onBack()", v -> {
            if (!"true".equals(v)) moveTaskToBack(true);
        });
    }

    private String readAsset(String name) {
        try (InputStream in = getAssets().open(name)) {
            ByteArrayOutputStream bo = new ByteArrayOutputStream();
            byte[] b = new byte[65536];
            int n;
            while ((n = in.read(b)) > 0) bo.write(b, 0, n);
            return bo.toString("UTF-8");
        } catch (Exception e) {
            return "<h1>UI missing: " + e + "</h1>";
        }
    }

    private File modelsDir() {
        File d = new File(getFilesDir(), "models");
        d.mkdirs();
        return d;
    }

    private void js(String code) {
        runOnUiThread(() -> web.evaluateJavascript(code, null));
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req != REQ_IMPORT) return;
        if (res != RESULT_OK || data == null || data.getData() == null) {
            js("onImportDone(false, 'Cancelled')");
            return;
        }
        final Uri uri = data.getData();
        new Thread(() -> copyModel(uri), "import").start();
    }

    private void copyModel(Uri uri) {
        String name = "model.gguf";
        long size = -1;
        try (Cursor c = getContentResolver().query(uri, null, null, null, null)) {
            if (c != null && c.moveToFirst()) {
                int ni = c.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                int si = c.getColumnIndex(OpenableColumns.SIZE);
                if (ni >= 0) name = c.getString(ni);
                if (si >= 0) size = c.getLong(si);
            }
        } catch (Exception ignored) { }
        name = name.replaceAll("[^A-Za-z0-9._-]", "_");
        if (!name.toLowerCase().endsWith(".gguf")) {
            js("onImportDone(false, " + JSONObject.quote("Not a .gguf file: " + name) + ")");
            return;
        }
        File tmp = new File(modelsDir(), name + ".part");
        File dst = new File(modelsDir(), name);
        try (InputStream in = getContentResolver().openInputStream(uri);
             OutputStream out = new FileOutputStream(tmp)) {
            byte[] buf = new byte[4 << 20];
            long done = 0, lastPct = -1;
            int n;
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
                done += n;
                long pct = size > 0 ? done * 100 / size : -1;
                if (pct != lastPct) {
                    lastPct = pct;
                    js("onImportProgress(" + pct + "," + JSONObject.quote(name) + ")");
                }
            }
        } catch (Exception e) {
            tmp.delete();
            js("onImportDone(false, " + JSONObject.quote("Import failed: " + e.getMessage()) + ")");
            return;
        }
        if (!tmp.renameTo(dst)) {
            js("onImportDone(false, 'Could not save file')");
            return;
        }
        js("onImportDone(true, " + JSONObject.quote(name) + ")");
    }

    /** Methods callable from the page as window.Native.*. */
    class Bridge {
        @JavascriptInterface
        public String deviceInfo() {
            try {
                ActivityManager.MemoryInfo mi = new ActivityManager.MemoryInfo();
                getSystemService(ActivityManager.class).getMemoryInfo(mi);
                JSONObject o = new JSONObject();
                o.put("device", Build.MANUFACTURER + " " + Build.MODEL);
                o.put("soc", Build.SOC_MANUFACTURER + " " + Build.SOC_MODEL);
                o.put("cores", Runtime.getRuntime().availableProcessors());
                o.put("ramGB", Math.round(mi.totalMem / 1e9 * 10) / 10.0);
                o.put("availGB", Math.round(mi.availMem / 1e9 * 10) / 10.0);
                o.put("android", Build.VERSION.RELEASE);
                o.put("version", getPackageManager().getPackageInfo(getPackageName(), 0).versionName);
                return o.toString();
            } catch (Exception e) { return "{}"; }
        }

        @JavascriptInterface
        public String listModels() {
            JSONArray a = new JSONArray();
            File[] fs = modelsDir().listFiles();
            if (fs != null) {
                Arrays.sort(fs);
                for (File f : fs) {
                    if (!f.getName().endsWith(".gguf")) continue;
                    try {
                        a.put(new JSONObject().put("name", f.getName()).put("size", f.length()));
                    } catch (Exception ignored) { }
                }
            }
            return a.toString();
        }

        @JavascriptInterface
        public void importModel() {
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.setType("*/*");
            startActivityForResult(i, REQ_IMPORT);
        }

        @JavascriptInterface
        public boolean deleteModel(String name) {
            if (name.equals(EngineService.activeModel) && EngineService.isRunning()) return false;
            return new File(modelsDir(), new File(name).getName()).delete();
        }

        @JavascriptInterface
        public String getSettings() { return prefs.getString("json", "{}"); }

        @JavascriptInterface
        public void saveSettings(String json) { prefs.edit().putString("json", json).apply(); }

        @JavascriptInterface
        public String start(String json) {
            try {
                JSONObject o = new JSONObject(json);
                String model = new File(o.getString("model")).getName();
                File mf = new File(modelsDir(), model);
                if (!mf.exists()) return "Model not found: " + model;
                int threads = o.optInt("threads", 6);
                int draft = o.optInt("draft", 3);
                int ctx = o.optInt("ctx", 8192);
                int cores = Runtime.getRuntime().availableProcessors();

                ArrayList<String> a = new ArrayList<>(Arrays.asList(
                        "-m", mf.getAbsolutePath(),
                        "-t", String.valueOf(threads),
                        "-tb", String.valueOf(cores),
                        "-c", String.valueOf(ctx),
                        "-np", "1",
                        "-fa", "on",
                        "-ctk", "q8_0", "-ctv", "q8_0",
                        "--jinja",
                        "--reasoning", "auto",  // thinking is chosen per message by the UI
                        "--no-webui",
                        "--host", "127.0.0.1",
                        "--port", String.valueOf(EngineService.PORT)));
                if (draft > 0) {
                    a.addAll(Arrays.asList("--spec-type", "draft-mtp",
                            "--spec-draft-n-max", String.valueOf(draft)));
                }
                EngineService.activeModel = model;
                Intent i = new Intent(MainActivity.this, EngineService.class);
                i.putStringArrayListExtra(EngineService.EXTRA_ARGS, a);
                startForegroundService(i);
                return "";
            } catch (Exception e) {
                return "Could not start: " + e.getMessage();
            }
        }

        @JavascriptInterface
        public void stop() {
            EngineService.stopEngine();
            stopService(new Intent(MainActivity.this, EngineService.class));
        }

        @JavascriptInterface
        public String status() {
            try {
                PowerManager pm = getSystemService(PowerManager.class);
                float head = pm.getThermalHeadroom(10);
                return new JSONObject()
                        .put("running", EngineService.isRunning())
                        .put("model", EngineService.activeModel)
                        .put("exit", EngineService.lastExit)
                        .put("thermal", pm.getCurrentThermalStatus())
                        .put("headroom", Float.isNaN(head) ? -1 : head)
                        .toString();
            } catch (Exception e) { return "{}"; }
        }

        @JavascriptInterface
        public String logs() { return EngineService.logTail(120); }

        @JavascriptInterface
        public void copy(String text) {
            ClipboardManager cm = getSystemService(ClipboardManager.class);
            cm.setPrimaryClip(ClipData.newPlainText("Airplane Mode AI", text));
        }

        @JavascriptInterface
        public double freeGB() {
            return new StatFs(getFilesDir().getAbsolutePath()).getAvailableBytes() / 1e9;
        }

        /** Conversations are stored as one JSON file in app-private storage (never leaves the phone). */
        @JavascriptInterface
        public String readChats() {
            File f = new File(getFilesDir(), "chats.json");
            if (!f.exists()) return "";
            try (InputStream in = new java.io.FileInputStream(f)) {
                ByteArrayOutputStream bo = new ByteArrayOutputStream();
                byte[] b = new byte[65536];
                int n;
                while ((n = in.read(b)) > 0) bo.write(b, 0, n);
                return bo.toString("UTF-8");
            } catch (Exception e) { return ""; }
        }

        @JavascriptInterface
        public synchronized boolean writeChats(String json) {
            File tmp = new File(getFilesDir(), "chats.json.tmp");
            File f = new File(getFilesDir(), "chats.json");
            try (FileOutputStream out = new FileOutputStream(tmp)) {
                out.write(json.getBytes("UTF-8"));
                out.getFD().sync();
            } catch (Exception e) { return false; }
            return tmp.renameTo(f);
        }

        @JavascriptInterface
        public String downloadingName() { return downloading; }

        @JavascriptInterface
        public void cancelDownload() { cancelDownload = true; }

        /** Downloads a model straight into the app, resuming a partial file if there is one. */
        @JavascriptInterface
        public void downloadModel(String url, String fileName) {
            if (!downloading.isEmpty()) return;
            final String name = new File(fileName).getName();
            downloading = name;
            cancelDownload = false;
            new Thread(() -> runDownload(url, name), "download").start();
        }
    }

    private void runDownload(String url, String name) {
        File part = new File(modelsDir(), name + ".part");
        File dst = new File(modelsDir(), name);
        PowerManager.WakeLock wl = getSystemService(PowerManager.class)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "airplanemodeai:download");
        wl.acquire(2 * 60 * 60 * 1000L);
        HttpURLConnection c = null;
        try {
            long have = part.exists() ? part.length() : 0;
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setInstanceFollowRedirects(true);
            c.setConnectTimeout(20000);
            c.setReadTimeout(30000);
            c.setRequestProperty("User-Agent", "AirplaneModeAI/1.3");
            if (have > 0) c.setRequestProperty("Range", "bytes=" + have + "-");
            int code = c.getResponseCode();
            if (code == 416) { part.delete(); throw new Exception("Saved part was stale and was removed. Tap Download again."); }
            if (code != 200 && code != 206) throw new Exception("Server answered HTTP " + code);
            if (code == 200) have = 0;  // server ignored the range: start over
            long total = c.getContentLengthLong();
            if (total > 0) total += have;
            long free = new StatFs(getFilesDir().getAbsolutePath()).getAvailableBytes();
            if (total > 0 && total - have > free - 300_000_000L)
                throw new Exception(String.format("Not enough storage: need %.1f GB free", (total - have) / 1e9));

            try (InputStream in = c.getInputStream();
                 RandomAccessFile out = new RandomAccessFile(part, "rw")) {
                out.setLength(have);
                out.seek(have);
                byte[] buf = new byte[1 << 20];
                long done = have, lastT = System.currentTimeMillis(), lastB = done;
                int n;
                while ((n = in.read(buf)) > 0) {
                    if (cancelDownload) throw new InterruptedException("cancelled");
                    out.write(buf, 0, n);
                    done += n;
                    long now = System.currentTimeMillis();
                    if (now - lastT >= 500) {
                        double bps = (done - lastB) * 1000.0 / (now - lastT);
                        lastT = now; lastB = done;
                        js("onDownloadProgress(" + JSONObject.quote(name) + "," + done + "," + total + "," + Math.round(bps) + ")");
                    }
                }
                if (total > 0 && done < total) throw new Exception("Connection dropped. Tap Download to resume.");
            }
            if (!part.renameTo(dst)) throw new Exception("Could not save the file");
            js("onDownloadDone(true," + JSONObject.quote(name) + ")");
        } catch (InterruptedException e) {
            js("onDownloadDone(false,'Download paused. Tap Download to resume.')");
        } catch (Exception e) {
            js("onDownloadDone(false," + JSONObject.quote(e.getMessage() == null ? e.toString() : e.getMessage()) + ")");
        } finally {
            if (c != null) c.disconnect();
            if (wl.isHeld()) wl.release();
            downloading = "";
        }
    }
}
