package com.datawatch.ng

import android.app.usage.NetworkStatsManager
import android.content.Context
import android.content.Intent
import android.net.TrafficStats
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.datawatch.ng/usage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getTotalRxBytes" -> {
                    val rx = TrafficStats.getTotalRxBytes()
                    val tx = TrafficStats.getTotalTxBytes()
                    result.success((rx + tx).toInt())
                }
                "openUsageSettings" -> {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(true)
                }
                "getPerAppUsage" -> {
                    try {
                        val nsm = getSystemService(Context.NETWORK_STATS_SERVICE) as NetworkStatsManager
                        val end = System.currentTimeMillis()
                        val start = end - (24 * 60 * 60 * 1000)
                        val pm = packageManager
                        val apps = pm.getInstalledApplications(0)
                        val list = mutableListOf<Map<String, Any>>()
                        for (app in apps) {
                            try {
                                val summary = nsm.queryDetailsForUid(android.net.ConnectivityManager.TYPE_MOBILE, null, start, end, app.uid)
                                var rx = 0L; var tx = 0L
                                while (summary.hasNextBucket()) {
                                    val b = android.app.usage.NetworkStats.Bucket()
                                    summary.getNextBucket(b)
                                    rx += b.rxBytes; tx += b.txBytes
                                }
                                summary.close()
                                if (rx + tx > 0) {
                                    list.add(mapOf("package" to app.packageName, "name" to pm.getApplicationLabel(app).toString(), "totalMB" to (rx + tx) / 1024.0 / 1024.0))
                                }
                            } catch (e: Exception) {}
                        }
                        list.sortByDescending { it["totalMB"] as Double }
                        result.success(list.take(20))
                    } catch (e: Exception) { result.error("ERR", e.message, null) }
                }
                "startForegroundService" -> {
                    val intent = Intent(this, DataWatchService::class.java).apply {
                        putExtra("bundleSizeMB", call.argument<Double>("bundleSizeMB") ?: 2048.0)
                        putExtra("bundlePrice", call.argument<Double>("bundlePrice") ?: 1000.0)
                        putExtra("alertAt", call.argument<Double>("alertAt") ?: 0.8)
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(intent) else startService(intent)
                    result.success(true)
                }
                "stopForegroundService" -> {
                    stopService(Intent(this, DataWatchService::class.java))
                    result.success(true)
                }
                "showNotification" -> {
                    val title = call.argument<String>("title") ?: "DataWatch"
                    val body = call.argument<String>("body") ?: ""
                    val channelId = "datawatch_alerts"
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val ch = android.app.NotificationChannel(channelId, "DataWatch Alerts", android.app.NotificationManager.IMPORTANCE_HIGH)
                        nm.createNotificationChannel(ch)
                    }
                    val intent = Intent(this, MainActivity::class.java)
                    val pending = android.app.PendingIntent.getActivity(this, 0, intent, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)
                    val notif = androidx.core.app.NotificationCompat.Builder(this, channelId)
                        .setSmallIcon(android.R.drawable.ic_dialog_alert)
                        .setContentTitle(title).setContentText(body)
                        .setStyle(androidx.core.app.NotificationCompat.BigTextStyle().bigText(body))
                        .setPriority(androidx.core.app.NotificationCompat.PRIORITY_HIGH)
                        .setContentIntent(pending).setAutoCancel(true)
                        .setVibrate(longArrayOf(0, 500, 200, 500)).build()
                    nm.notify(System.currentTimeMillis().toInt(), notif)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
