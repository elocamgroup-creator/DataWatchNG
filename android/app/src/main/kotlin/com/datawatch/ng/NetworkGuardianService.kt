package com.datawatch.ng

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import java.io.FileInputStream
import java.util.concurrent.atomic.AtomicBoolean

class NetworkGuardianService : VpnService() {

    companion object {
        const val ACTION_STOP = "com.datawatch.ng.STOP_GUARDIAN"
        const val ACTION_START = "com.datawatch.ng.START_GUARDIAN"

        @Volatile var isRunning: Boolean = false
            private set

        private const val CHANNEL_ID = "datawatch_guardian"
        private const val NOTIFICATION_ID = 1002
    }

    private val stopping = AtomicBoolean(true)
    private var vpnInterface: ParcelFileDescriptor? = null
    private var worker: Thread? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopVpn()
            stopForeground(true)
            stopSelf()
            return START_NOT_STICKY
        }

        createNotificationChannel()
        startForeground(NOTIFICATION_ID, notification())

        // A second Start command replaces the existing tunnel cleanly.
        if (isRunning || vpnInterface != null) stopVpn()

        try {
            val blockedApps = getSharedPreferences("guardian_settings", MODE_PRIVATE)
                .getStringSet("blocked_packages", mutableSetOf<String>())
                ?.toSet() ?: emptySet()

            if (blockedApps.isEmpty()) {
                stopForeground(true)
                stopSelf()
                return START_NOT_STICKY
            }

            val builder = Builder()
                .setSession("DataWatch App Guardian")
                .addAddress("10.77.0.1", 32)
                .addRoute("0.0.0.0", 0)
                .addAddress("fd77:77::1", 128)
                .addRoute("::", 0)
                .setMtu(1500)

            var allowedCount = 0
            for (packageName in blockedApps) {
                try {
                    // Only selected apps enter this VPN; other apps bypass it.
                    builder.addAllowedApplication(packageName)
                    allowedCount++
                } catch (_: Exception) {
                    // Ignore apps that were uninstalled after selection.
                }
            }

            if (allowedCount == 0) {
                stopForeground(true)
                stopSelf()
                return START_NOT_STICKY
            }

            val established = builder.establish()
            if (established == null) {
                stopForeground(true)
                stopSelf()
                return START_NOT_STICKY
            }

            vpnInterface = established
            stopping.set(false)
            isRunning = true

            val descriptor = established.fileDescriptor
            worker = Thread {
                try {
                    FileInputStream(descriptor).use { input ->
                        val packet = ByteArray(32767)
                        while (!stopping.get()) {
                            val count = input.read(packet)
                            if (count < 0) break
                            // Intentionally discard selected-app packets while blocked.
                        }
                    }
                } catch (_: Exception) {
                    // Closing the descriptor terminates the packet reader.
                }
            }.also {
                it.name = "DataWatchGuardian"
                it.start()
            }
        } catch (_: Exception) {
            stopVpn()
            stopForeground(true)
            stopSelf()
        }

        return START_NOT_STICKY
    }

    private fun stopVpn() {
        stopping.set(true)
        isRunning = false

        try {
            vpnInterface?.close()
        } catch (_: Exception) {
        }
        vpnInterface = null

        val oldWorker = worker
        worker = null
        if (oldWorker != null && oldWorker !== Thread.currentThread()) {
            try {
                oldWorker.join(300)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Network Guardian",
                NotificationManager.IMPORTANCE_LOW
            )
            channel.description = "Shows when DataWatch is blocking network traffic"
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    private fun notification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("DataWatch Network Guardian")
            .setContentText("Selected app network traffic is being blocked")
            .setSmallIcon(android.R.drawable.stat_notify_sync)
            .setOngoing(true)
            .build()
    }

    override fun onRevoke() {
        stopVpn()
        stopSelf()
        super.onRevoke()
    }

    override fun onDestroy() {
        stopVpn()
        stopForeground(true)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?) = super.onBind(intent)
}
