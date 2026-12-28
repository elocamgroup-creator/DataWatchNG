package com.datawatch.ng

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.net.TrafficStats
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

class DataWatchService : Service() {

    companion object {
        private const val CHANNEL_ID = "datawatch_monitoring"
        private const val NOTIFICATION_ID = 1001
        private const val PREFS = "datawatch_monitoring"
        private const val INTERVAL_MS = 1000L
    }

    private val handler = Handler(Looper.getMainLooper())

    private val sampler = object : Runnable {
        override fun run() {
            sampleTraffic()
            handler.postDelayed(this, INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        startForeground(NOTIFICATION_ID, buildNotification())
        startMonitoringSession()
        sampleTraffic()
        handler.postDelayed(sampler, INTERVAL_MS)
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int
    ): Int = START_STICKY

    private fun startMonitoringSession() {
        val rx = TrafficStats.getMobileRxBytes()
        val tx = TrafficStats.getMobileTxBytes()
        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
        prefs.edit()
            .putLong("session_base_rx", if (rx >= 0) rx else 0L)
            .putLong("session_base_tx", if (tx >= 0) tx else 0L)
            .putLong("session_start_time", android.os.SystemClock.elapsedRealtime())
            .putLong("background_rx_total", 0L)
            .putLong("background_tx_total", 0L)
            .putLong("last_sample_time", System.currentTimeMillis())
            .apply()
    }

    private fun sampleTraffic() {
        val rx = TrafficStats.getMobileRxBytes()
        val tx = TrafficStats.getMobileTxBytes()
        if (rx < 0 || tx < 0) return
        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
        var baseRx = prefs.getLong("session_base_rx", rx)
        var baseTx = prefs.getLong("session_base_tx", tx)
        // If Android resets a counter, rebase both directions to avoid stale totals.
        if (rx < baseRx || tx < baseTx) {
            baseRx = rx
            baseTx = tx
            prefs.edit().putLong("session_base_rx", baseRx).putLong("session_base_tx", baseTx).apply()
        }
        prefs.edit()
            .putLong("background_rx_total", (rx - baseRx).coerceAtLeast(0L))
            .putLong("background_tx_total", (tx - baseTx).coerceAtLeast(0L))
            .putLong("last_sample_time", System.currentTimeMillis())
            .apply()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "DataWatch Monitoring",
                NotificationManager.IMPORTANCE_LOW
            )
            channel.description = "DataWatch background monitoring status"
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("DataWatch Nigeria")
            .setContentText("Background traffic monitoring is active")
            .setSmallIcon(android.R.drawable.stat_notify_sync)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        handler.removeCallbacks(sampler)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
