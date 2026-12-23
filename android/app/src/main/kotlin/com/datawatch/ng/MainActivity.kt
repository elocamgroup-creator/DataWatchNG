package com.datawatch.ng

import android.Manifest
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.net.TrafficStats
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.datawatch.ng/usage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getTotalRxBytes" -> {
                    val value = TrafficStats.getMobileRxBytes()
                    result.success(if (value < 0) 0L else value)
                }

                "getTotalTxBytes" -> {
                    val value = TrafficStats.getMobileTxBytes()
                    result.success(if (value < 0) 0L else value)
                }

                "getNetworkInfo" -> result.success(getNetworkInfo())

                "requestPhonePermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                        checkSelfPermission(Manifest.permission.READ_PHONE_STATE) !=
                        android.content.pm.PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(
                            arrayOf(Manifest.permission.READ_PHONE_STATE), 1001
                        )
                    }
                    result.success(true)
                }

                "openUsageSettings" -> {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(true)
                }

                "hasUsageAccess" -> result.success(hasUsageAccess())

                "getPerAppUsage" -> result.success(emptyList<Map<String, Any>>())

                "startForegroundService" -> {
                    val intent = Intent(this, DataWatchService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(true)
                }

                "stopForegroundService" -> {
                    stopService(Intent(this, DataWatchService::class.java))
                    result.success(true)
                }

                "showNotification" -> result.success(false)

                else -> result.notImplemented()
            }
        }
    }

    private fun hasUsageAccess(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun getNetworkInfo(): Map<String, Any> {
        val info = mutableMapOf<String, Any>(
            "operator" to "Unknown",
            "simOperator" to "Unknown",
            "simCount" to 0
        )

        if (checkSelfPermission(Manifest.permission.READ_PHONE_STATE) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            info["permissionRequired"] = true
            return info
        }

        try {
            val manager = getSystemService(TELEPHONY_SERVICE) as TelephonyManager
            info["operator"] =
                manager.networkOperatorName?.takeIf { it.isNotBlank() } ?: "Unknown"
            info["simOperator"] =
                manager.simOperatorName?.takeIf { it.isNotBlank() } ?: "Unknown"

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                val subscriptions =
                    getSystemService(TELEPHONY_SUBSCRIPTION_SERVICE) as SubscriptionManager
                info["simCount"] =
                    subscriptions.activeSubscriptionInfoList?.size ?: 0
            }
        } catch (_: Exception) {
            info["permissionRequired"] = true
        }

        return info
    }
}
