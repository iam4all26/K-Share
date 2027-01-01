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
    private final ExecutorService pool = Executors.newFixedThreadPool(3);
    private final Handler main = new Handler(Looper.getMainLooper());
    private MethodChannel channel;
    private Context app;

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        Context context = binding.getApplicationContext();
        app = context;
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
                } else if (call.method.equals("status")) {
                    TransferService.show(context, call.argument("text"), call.<Integer>argument("percent"));
                    value = null;
                } else if (call.method.equals("hideStatus")) {
                    TransferService.hide(context);
                    value = null;
                } else if (call.method.equals("settings")) {
                    context.startActivity(new Intent(android.provider.Settings.ACTION_WIRELESS_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                    value = null;
                } else if (call.method.equals("duration")) value = duration((String) call.arguments);
                else value = cachedThumb(context, (String) call.arguments);
                main.post(() -> result.success(value));
            } catch (Exception e) {
                main.post(() -> result.error("kshare", e.toString(), null));
            }
        }));
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        TransferService.hide(app);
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

    private byte[] cachedThumb(Context context, String path) throws Exception {
        File source = new File(path);
        File dir = new File(context.getCacheDir(), "thumbs");
        dir.mkdirs();
        File saved = new File(dir, Integer.toHexString(path.hashCode()) + "_" + source.lastModified());
        if (saved.length() > 0) {
            byte[] data = new byte[(int) saved.length()];
            try (java.io.DataInputStream in = new java.io.DataInputStream(new java.io.FileInputStream(saved))) {
                in.readFully(data);
            }
            return data;
        }
        String ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase(java.util.Locale.ROOT);
        boolean image = java.util.Arrays.asList("jpg", "jpeg", "png", "gif", "webp", "heic", "bmp").contains(ext);
        byte[] data = image ? picture(path) : thumb(path);
        if (data != null) {
            try (java.io.FileOutputStream out = new java.io.FileOutputStream(saved)) {
                out.write(data);
            }
        }
        return data;
    }

    private byte[] picture(String path) throws Exception {
        android.graphics.BitmapFactory.Options o = new android.graphics.BitmapFactory.Options();
        o.inJustDecodeBounds = true;
        android.graphics.BitmapFactory.decodeFile(path, o);
        o.inSampleSize = 1;
        while (Math.min(o.outWidth, o.outHeight) / (o.inSampleSize * 2) >= 200) o.inSampleSize *= 2;
        o.inJustDecodeBounds = false;
        Bitmap b = android.graphics.BitmapFactory.decodeFile(path, o);
        if (b == null) return null;
        int turn = new android.media.ExifInterface(path).getAttributeInt("Orientation", 1);
        android.graphics.Matrix m = new android.graphics.Matrix();
        if (turn == 3) m.postRotate(180);
        else if (turn == 6) m.postRotate(90);
        else if (turn == 8) m.postRotate(270);
        float scale = Math.min(1f, 240f / Math.min(b.getWidth(), b.getHeight()));
        m.postScale(scale, scale);
        return bytes(Bitmap.createBitmap(b, 0, 0, b.getWidth(), b.getHeight(), m, true),
                Bitmap.CompressFormat.JPEG);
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
