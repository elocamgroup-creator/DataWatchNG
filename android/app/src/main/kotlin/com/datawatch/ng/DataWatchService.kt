package com.datawatch.ng

import android.app.*
import android.content.Context
import android.content.Intent
import android.net.TrafficStats
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat

class DataWatchService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var lastRx: Long = -1
    private var lastTx: Long = -1
    private var totalMB: Double = 0.0
    private var warned80 = false
    private var warned100 = false
    private var bundleSizeMB: Double = 2048.0
    private var bundlePrice: Double = 1000.0
    private var alertAt: Double = 0.8
    private val runnable = object : Runnable {
        override fun run() { checkUsage(); handler.postDelayed(this, 5000) }
    }
    override fun onCreate() {
        super.onCreate()
        lastRx = TrafficStats.getTotalRxBytes()
        lastTx = TrafficStats.getTotalTxBytes()
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        bundleSizeMB = intent?.getDoubleExtra("bundleSizeMB", 2048.0) ?: 2048.0
        bundlePrice = intent?.getDoubleExtra("bundlePrice", 1000.0) ?: 1000.0
        alertAt = intent?.getDoubleExtra("alertAt", 0.8) ?: 0.8
        startForeground(NOTIF_ID, buildNotification(0.0, 0.0))
        handler.post(runnable)
        return START_STICKY
    }
    private fun checkUsage() {
        val rx = TrafficStats.getTotalRxBytes()
        val tx = TrafficStats.getTotalTxBytes()
        if (lastRx == -1L) { lastRx = rx; lastTx = tx; return }
        val diff = (rx - lastRx) + (tx - lastTx)
        lastRx = rx; lastTx = tx
        val mbPerSec = diff / 1024.0 / 1024.0
        totalMB += mbPerSec
        val costPerMB = bundlePrice / bundleSizeMB
        val cost = totalMB * costPerMB
        val percent = totalMB / bundleSizeMB
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIF_ID, buildNotification(mbPerSec, percent))
        if (percent >= alertAt && !warned80) {
            warned80 = true
            sendAlert("⚠️ ${(alertAt*100).toInt()}% Data Used", "You have used ${String.format("%.2f", totalMB/1024)}GB of ${String.format("%.1f", bundleSizeMB/1024)}GB. ${(bundleSizeMB - totalMB).toInt()}MB left. Cost: ₦${cost.toInt()}")
        }
        if (percent >= 1.0 && !warned100) {
            warned100 = true
            sendAlert("🔴 Bundle Finished!", "Your bundle is finished. Buy a new bundle to avoid airtime charges.")
        }
    }
    private fun buildNotification(mbPerSec: Double, percent: Double): Notification {
        val channelId = "datawatch_live"
        createChannel(channelId, "DataWatch Live", NotificationManager.IMPORTANCE_LOW)
        val intent = Intent(this, MainActivity::class.java)
        val pending = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val remaining = (bundleSizeMB - totalMB).coerceAtLeast(0.0)
        val cost = totalMB * (bundlePrice / bundleSizeMB)
        return NotificationCompat.Builder(this, channelId)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("DataWatch • ${String.format("%.2f", mbPerSec)} MB/s • ${String.format("%.1f", percent*100)}% used")
            .setContentText("${String.format("%.2f", totalMB/1024)}GB used • ${remaining.toInt()}MB left • ₦${cost.toInt()} spent")
            .setOngoing(true).setContentIntent(pending).setPriority(NotificationCompat.PRIORITY_LOW).build()
    }
    private fun sendAlert(title: String, body: String) {
        val channelId = "datawatch_alerts"
        createChannel(channelId, "DataWatch Alerts", NotificationManager.IMPORTANCE_HIGH)
        val intent = Intent(this, MainActivity::class.java)
        val pending = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notif = NotificationCompat.Builder(this, channelId)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle(title).setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pending).setAutoCancel(true)
            .setVibrate(longArrayOf(0, 500, 200, 500))
            .setSound(android.provider.Settings.System.DEFAULT_NOTIFICATION_URI).build()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(System.currentTimeMillis().toInt(), notif)
    }
    private fun createChannel(id: String, name: String, importance: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(id) == null) nm.createNotificationChannel(NotificationChannel(id, name, importance))
        }
    }
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() { handler.removeCallbacks(runnable); super.onDestroy() }
    companion object { const val NOTIF_ID = 1001 }
}
