package com.datawatch.ng

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.net.TrafficStats
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.io.BufferedReader
import java.io.File
import java.io.FileReader

class DataWatchService : Service() {

    companion object {
        private const val CHANNEL_ID = "datawatch_monitoring"
        private const val ALERT_CHANNEL_ID = "datawatch_connection_alerts"
        private const val NOTIFICATION_ID = 1001
        private const val PREFS = "datawatch_monitoring"
        private const val GUARDIAN_PREFS = "guardian_settings"
        private const val INTERVAL_MS = 1000L
        private const val DEVICE_SCAN_INTERVAL_MS = 30000L
    }

    private val handler = Handler(Looper.getMainLooper())
    private var lastDeviceScanAt = 0L
    private var scanInProgress = false

    private val sampler = object : Runnable {
        override fun run() {
            sampleTraffic()
            val now = System.currentTimeMillis()
            if (!scanInProgress && now - lastDeviceScanAt >= DEVICE_SCAN_INTERVAL_MS) {
                lastDeviceScanAt = now
                scanNetworkDevices()
            }
            handler.postDelayed(this, INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannels()
        startForeground(NOTIFICATION_ID, buildNotification())
        startMonitoringSession()
        sampleTraffic()
        scanNetworkDevices()
        lastDeviceScanAt = System.currentTimeMillis()
        handler.postDelayed(sampler, INTERVAL_MS)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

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

    // Best-effort only: Android's ARP cache is not a complete tether-client API.
    // This scan runs inside the existing foreground monitoring service, not the UI.
    private fun scanNetworkDevices() {
        if (scanInProgress) return
        scanInProgress = true
        Thread {
            val current = readArpDevices()
            if (current.isNotEmpty()) {
                val prefs = getSharedPreferences(GUARDIAN_PREFS, MODE_PRIVATE)
                val previous = prefs.getStringSet("guardian_present_devices", emptySet())?.toSet()
                    ?: emptySet()
                val newlySeen = current.filter { !previous.contains(it.first) }
                prefs.edit()
                    .putStringSet("guardian_present_devices", current.map { it.first }.toSet())
                    .apply()
                newlySeen.forEach { device ->
                    postConnectionAlert(device.second, device.first)
                }
            }
            handler.post { scanInProgress = false }
        }.start()
    }

    private fun readArpDevices(): List<Pair<String, String>> {
        val found = linkedMapOf<String, String>()
        try {
            BufferedReader(FileReader(File("/proc/net/arp"))).use { reader ->
                reader.readLine()
                reader.forEachLine { line ->
                    val parts = line.trim().split(Regex("\\s+"))
                    if (parts.size >= 4) {
                        val ip = parts[0]
                        val mac = parts[3].lowercase()
                        if (mac.matches(Regex("^(?:[0-9a-f]{2}:){5}[0-9a-f]{2}$")) &&
                            mac != "00:00:00:00:00:00") {
                            found[mac] = ip
                        }
                    }
                }
            }
        } catch (_: Exception) {
            // Some Android builds restrict or do not populate the ARP cache.
        }
        return found.entries.map { Pair(it.key, it.value) }
    }

    private fun postConnectionAlert(ip: String, mac: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) return

        val manager = getSystemService(NotificationManager::class.java)
        val notification = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_notify_more)
            .setContentTitle("New network device detected")
            .setContentText("A device appeared on your network • $ip")
            .setStyle(NotificationCompat.BigTextStyle().bigText(
                "DataWatchNG detected a newly visible network device. IP: $ip. Device address: $mac. Discovery is best-effort; this does not mean the device has been blocked."
            ))
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .build()
        manager.notify((mac.hashCode() and 0x7fffffff), notification)
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val monitoring = NotificationChannel(
                CHANNEL_ID, "DataWatch Monitoring", NotificationManager.IMPORTANCE_LOW
            ).apply { description = "DataWatch background traffic monitoring status" }
            val alerts = NotificationChannel(
                ALERT_CHANNEL_ID, "Network connection alerts", NotificationManager.IMPORTANCE_DEFAULT
            ).apply { description = "Alerts when DataWatch detects a newly visible network device" }
            manager.createNotificationChannel(monitoring)
            manager.createNotificationChannel(alerts)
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
            .setContentText("Background traffic and network monitoring is active")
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
