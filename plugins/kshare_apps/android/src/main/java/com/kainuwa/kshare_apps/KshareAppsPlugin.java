package com.kainuwa.kshare_apps;

import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.Drawable;
import android.media.MediaMetadataRetriever;
import android.os.Handler;
import android.os.Looper;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class KshareAppsPlugin implements FlutterPlugin {
    private final ExecutorService pool = Executors.newFixedThreadPool(2);
    private final Handler main = new Handler(Looper.getMainLooper());
    private MethodChannel channel;

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        Context context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "kshare_apps");
        channel.setMethodCallHandler((call, result) -> pool.execute(() -> {
            try {
                final Object value;
                if (call.method.equals("apps")) value = apps(context);
                else if (call.method.equals("storage")) {
                    android.os.StatFs s = new android.os.StatFs(android.os.Environment.getExternalStorageDirectory().getPath());
                    value = java.util.Arrays.asList(s.getTotalBytes(), s.getAvailableBytes());
                }
                else if (call.method.equals("open")) {
                    open(context, (String) call.arguments);
                    value = null;
                } else if (call.method.equals("vibrate")) {
                    ((android.os.Vibrator) context.getSystemService(Context.VIBRATOR_SERVICE)).vibrate(250);
                    value = null;
                } else if (call.method.equals("settings")) {
                    context.startActivity(new Intent(android.provider.Settings.ACTION_WIRELESS_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                    value = null;
                } else if (call.method.equals("duration")) value = duration((String) call.arguments);
                else value = thumb((String) call.arguments);
                main.post(() -> result.success(value));
            } catch (Exception e) {
                main.post(() -> result.error("kshare", e.toString(), null));
            }
        }));
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }

    private List<Map<String, Object>> apps(Context context) {
        PackageManager pm = context.getPackageManager();
        Intent launcher = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
        List<Map<String, Object>> list = new ArrayList<>();
        HashSet<String> seen = new HashSet<>();
        for (ResolveInfo r : pm.queryIntentActivities(launcher, 0)) {
            ApplicationInfo a = r.activityInfo.applicationInfo;
            if (!seen.add(a.packageName) || (a.flags & ApplicationInfo.FLAG_SYSTEM) != 0) continue;
            Map<String, Object> m = new HashMap<>();
            m.put("name", a.loadLabel(pm).toString());
            m.put("path", a.sourceDir);
            m.put("size", new File(a.sourceDir).length());
            m.put("split", a.splitSourceDirs != null);
            Drawable d = a.loadIcon(pm);
            Bitmap b = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888);
            d.setBounds(0, 0, 96, 96);
            d.draw(new Canvas(b));
            m.put("icon", bytes(b, Bitmap.CompressFormat.PNG));
            list.add(m);
        }
        return list;
    }

    private void open(Context context, String path) {
        String ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase(java.util.Locale.ROOT);
        String type = ext.equals("apk") ? "application/vnd.android.package-archive"
                : android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext);
        android.net.Uri uri = androidx.core.content.FileProvider.getUriForFile(
                context, context.getPackageName() + ".kshare.files", new File(path));
        Intent view = new Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, type == null ? "*/*" : type)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_GRANT_READ_URI_PERMISSION);
        context.startActivity(view);
    }

    private Long duration(String path) throws Exception {
        MediaMetadataRetriever r = new MediaMetadataRetriever();
        try {
            r.setDataSource(path);
            String ms = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION);
            return ms == null ? null : Long.parseLong(ms);
        } finally {
            r.release();
        }
    }

    private byte[] thumb(String path) throws Exception {
        MediaMetadataRetriever r = new MediaMetadataRetriever();
        try {
            r.setDataSource(path);
            Bitmap b = r.getFrameAtTime(1000000);
            if (b == null) return null;
            int h = Math.max(1, 160 * b.getHeight() / b.getWidth());
            return bytes(Bitmap.createScaledBitmap(b, 160, h, true), Bitmap.CompressFormat.JPEG);
        } finally {
            r.release();
        }
    }

    private static byte[] bytes(Bitmap b, Bitmap.CompressFormat format) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        b.compress(format, 80, out);
        return out.toByteArray();
    }
}
