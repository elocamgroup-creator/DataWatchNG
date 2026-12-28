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
        @Volatile var isRunning: Boolean = false
            private set
        private const val CHANNEL_ID = "datawatch_guardian"
        private const val NOTIFICATION_ID = 1002
    }

    private val stopping = AtomicBoolean(false)
    private var vpnInterface: ParcelFileDescriptor? = null
    private var worker: Thread? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (isRunning) return START_STICKY

        createNotificationChannel()
        startForeground(NOTIFICATION_ID, notification())

        try {
            val blockedApps = getSharedPreferences("guardian_settings", MODE_PRIVATE)
                .getStringSet("blocked_packages", mutableSetOf<String>()) ?: mutableSetOf<String>()
            if (blockedApps.isEmpty()) {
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
                    builder.addAllowedApplication(packageName)
                    allowedCount++
                } catch (_: Exception) {
                    // Ignore apps that were uninstalled after being selected.
                }
            }
            if (allowedCount == 0) {
                stopSelf()
                return START_NOT_STICKY
            }

            vpnInterface = builder.establish()
            if (vpnInterface == null) {
                stopSelf()
                return START_NOT_STICKY
            }

            stopping.set(false)
            isRunning = true
            worker = Thread {
                val input = FileInputStream(vpnInterface!!.fileDescriptor)
                val packet = ByteArray(32767)
                try {
                    while (!stopping.get()) {
                        val count = input.read(packet)
                        if (count < 0) break
                        // Deliberately discard packets while Guardian is enabled.
                    }
                } catch (_: Exception) {
                    // Closing the VPN descriptor ends the worker.
                } finally {
                    try { input.close() } catch (_: Exception) {}
                }
            }.also { it.name = "DataWatchGuardian"; it.start() }
        } catch (_: Exception) {
            stopSelf()
        }
        return START_STICKY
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
        stopSelf()
        super.onRevoke()
    }

    override fun onDestroy() {
        stopping.set(true)
        isRunning = false
        try { vpnInterface?.close() } catch (_: Exception) {}
        vpnInterface = null
        worker = null
        stopForeground(true)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?) = super.onBind(intent)
}
