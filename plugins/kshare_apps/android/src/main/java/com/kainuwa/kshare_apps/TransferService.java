package com.kainuwa.kshare_apps;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;
import androidx.core.app.NotificationCompat;
import androidx.core.app.ServiceCompat;

/** Keeps the app, CPU and Wi-Fi awake while phones are connected. */
public class TransferService extends Service {
    private static final int ID = 45870;
    private static volatile boolean running;
    private PowerManager.WakeLock wake;
    private WifiManager.WifiLock wifi;

    static void show(Context context, String text, int percent) {
        Intent i = new Intent(context, TransferService.class)
                .putExtra("text", text).putExtra("percent", percent);
        if (running) {
            manager(context).notify(ID, build(context, text, percent));
        } else if (Build.VERSION.SDK_INT >= 26) {
            context.startForegroundService(i);
        } else {
            context.startService(i);
        }
    }

    static void hide(Context context) {
        context.stopService(new Intent(context, TransferService.class));
    }

    private static NotificationManager manager(Context context) {
        return (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
    }

    private static Notification build(Context context, String text, int percent) {
        if (Build.VERSION.SDK_INT >= 26) {
            manager(context).createNotificationChannel(new NotificationChannel(
                    "transfer", "Transfers", NotificationManager.IMPORTANCE_LOW));
        }
        Intent open = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        NotificationCompat.Builder b = new NotificationCompat.Builder(context, "transfer")
                .setSmallIcon(android.R.drawable.stat_sys_upload)
                .setContentTitle("K-Share")
                .setContentText(text)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(PendingIntent.getActivity(
                        context, 0, open, PendingIntent.FLAG_IMMUTABLE));
        if (percent >= 0) b.setProgress(100, percent, false);
        return b.build();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        String text = intent == null ? "Connected" : intent.getStringExtra("text");
        int percent = intent == null ? -1 : intent.getIntExtra("percent", -1);
        ServiceCompat.startForeground(this, ID, build(this, text, percent),
                Build.VERSION.SDK_INT >= 29 ? ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC : 0);
        running = true;
        if (wake == null) {
            wake = ((PowerManager) getSystemService(POWER_SERVICE))
                    .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "kshare:transfer");
            wake.acquire(6 * 60 * 60 * 1000L);
            wifi = ((WifiManager) getApplicationContext().getSystemService(WIFI_SERVICE))
                    .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "kshare:transfer");
            wifi.acquire();
        }
        return START_NOT_STICKY;
    }

    public void onTimeout(int startId, int type) {
        stopSelf();
    }

    @Override
    public void onTaskRemoved(Intent rootIntent) {
        stopSelf();
    }

    @Override
    public void onDestroy() {
        running = false;
        if (wake != null && wake.isHeld()) wake.release();
        if (wifi != null && wifi.isHeld()) wifi.release();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
