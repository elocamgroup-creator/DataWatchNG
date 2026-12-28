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
        resetTrafficBaseline()
        sampleTraffic()
        handler.postDelayed(sampler, INTERVAL_MS)
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int
    ): Int = START_STICKY

    private fun resetTrafficBaseline() {
        val rx = TrafficStats.getMobileRxBytes()
        val tx = TrafficStats.getMobileTxBytes()
        if (rx < 0 || tx < 0) return

        getSharedPreferences(PREFS, MODE_PRIVATE).edit()
            .putLong("last_rx", rx)
            .putLong("last_tx", tx)
            .putLong("last_sample_time", System.currentTimeMillis())
            .apply()
    }

    private fun sampleTraffic() {
        val rx = TrafficStats.getMobileRxBytes()
        val tx = TrafficStats.getMobileTxBytes()

        // Negative values mean this device does not expose these counters.
        if (rx < 0 || tx < 0) return

        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)

        val previousRx = prefs.getLong("last_rx", -1L)
        val previousTx = prefs.getLong("last_tx", -1L)

        var addedRx = 0L
        var addedTx = 0L

        if (previousRx >= 0 && previousTx >= 0) {
            // Ignore negative deltas if Android resets its counters.
            if (rx >= previousRx) addedRx = rx - previousRx
            if (tx >= previousTx) addedTx = tx - previousTx
        }

        prefs.edit()
            .putLong("last_rx", rx)
            .putLong("last_tx", tx)
            .putLong(
                "background_rx_total",
                prefs.getLong("background_rx_total", 0L) + addedRx
            )
            .putLong(
                "background_tx_total",
                prefs.getLong("background_tx_total", 0L) + addedTx
            )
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
