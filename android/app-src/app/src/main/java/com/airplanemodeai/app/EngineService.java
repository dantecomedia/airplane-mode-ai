package com.airplanemodeai.app;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.IBinder;
import android.os.PowerManager;

import java.io.BufferedReader;
import java.io.File;
import java.io.InputStreamReader;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;

/**
 * Foreground service that owns the llama-server process (shipped as libllamaserver.so).
 * The process listens only on 127.0.0.1, so nothing is reachable from the network.
 */
public class EngineService extends Service {
    public static final int PORT = 8080;
    public static final String EXTRA_ARGS = "args";
    private static final String CHANNEL = "engine";

    // Shared state read by the UI bridge.
    static volatile Process process;
    static volatile String activeModel = "";
    static volatile String lastExit = "";
    private static final ArrayDeque<String> LOG = new ArrayDeque<>();

    private PowerManager.WakeLock wakeLock;

    static synchronized void log(String line) {
        LOG.addLast(line);
        while (LOG.size() > 300) LOG.removeFirst();
    }

    static synchronized String logTail(int n) {
        StringBuilder sb = new StringBuilder();
        int skip = Math.max(0, LOG.size() - n), i = 0;
        for (String s : LOG) if (i++ >= skip) sb.append(s).append('\n');
        return sb.toString();
    }

    static boolean isRunning() {
        Process p = process;
        return p != null && p.isAlive();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel(CHANNEL, "Local model engine",
                NotificationManager.IMPORTANCE_LOW));
        PendingIntent open = PendingIntent.getActivity(this, 0,
                new Intent(this, MainActivity.class), PendingIntent.FLAG_IMMUTABLE);
        Notification n = new Notification.Builder(this, CHANNEL)
                .setContentTitle("Airplane Mode AI is running")
                .setContentText("Your private AI is ready, fully offline")
                .setSmallIcon(android.R.drawable.ic_menu_manage)
                .setContentIntent(open)
                .setOngoing(true)
                .build();
        startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);

        if (wakeLock == null) {
            PowerManager pm = getSystemService(PowerManager.class);
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "airplanemodeai:engine");
            wakeLock.setReferenceCounted(false);
        }
        wakeLock.acquire(6 * 60 * 60 * 1000L);

        ArrayList<String> args = intent != null ? intent.getStringArrayListExtra(EXTRA_ARGS) : null;
        if (args != null) startEngine(args);
        return START_NOT_STICKY;
    }

    private synchronized void startEngine(List<String> args) {
        stopEngine();
        String exe = getApplicationInfo().nativeLibraryDir + "/libllamaserver.so";
        List<String> cmd = new ArrayList<>();
        cmd.add(exe);
        cmd.addAll(args);
        log("$ " + String.join(" ", cmd));
        try {
            ProcessBuilder pb = new ProcessBuilder(cmd).redirectErrorStream(true);
            File cache = new File(getFilesDir(), "cache");
            cache.mkdirs();
            pb.environment().put("LLAMA_CACHE", cache.getAbsolutePath());
            pb.environment().put("HOME", getFilesDir().getAbsolutePath());
            pb.directory(getFilesDir());
            final Process p = pb.start();
            process = p;
            lastExit = "";
            Thread reader = new Thread(() -> {
                try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                    String line;
                    while ((line = r.readLine()) != null) log(line);
                } catch (Exception ignored) { }
                try {
                    int code = p.waitFor();
                    lastExit = "engine exited with code " + code;
                    log(lastExit);
                } catch (InterruptedException ignored) { }
            }, "engine-log");
            reader.setDaemon(true);
            reader.start();
        } catch (Exception e) {
            lastExit = "failed to start engine: " + e;
            log(lastExit);
        }
    }

    static synchronized void stopEngine() {
        Process p = process;
        if (p != null) {
            p.destroy();
            try {
                if (!p.waitFor(3, java.util.concurrent.TimeUnit.SECONDS)) p.destroyForcibly();
            } catch (InterruptedException ignored) { p.destroyForcibly(); }
        }
        process = null;
    }

    @Override
    public void onDestroy() {
        stopEngine();
        if (wakeLock != null && wakeLock.isHeld()) wakeLock.release();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) { return null; }
}
