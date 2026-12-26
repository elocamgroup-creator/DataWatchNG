package com.datawatch.ng

import android.Manifest
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.TrafficStats
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.telephony.PhoneStateListener
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "com.datawatch.ng/usage"
    private val callChannelName = "com.datawatch.ng/calls"

    private var callEvents: EventChannel.EventSink? = null
    private var phoneListener: PhoneStateListener? = null
    private var telephonyManager: TelephonyManager? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->

            when (call.method) {
                "getTotalRxBytes" -> {
                    val value = TrafficStats.getMobileRxBytes()
                    result.success(if (value < 0) -1L else value)
                }

                "getTotalTxBytes" -> {
                    val value = TrafficStats.getMobileTxBytes()
                    result.success(if (value < 0) -1L else value)
                }

                "getNetworkInfo" -> result.success(getNetworkInfo())

                "requestPhonePermission" -> {
                    if (checkSelfPermission(Manifest.permission.READ_PHONE_STATE)
                        == PackageManager.PERMISSION_GRANTED
                    ) {
                        startCallListener()
                        result.success(true)
                    } else {
                        requestPermissions(
                            arrayOf(Manifest.permission.READ_PHONE_STATE),
                            1001
                        )
                        result.success(false)
                    }
                }

                "openUsageSettings" -> {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(true)
                }

                "hasUsageAccess" -> result.success(hasUsageAccess())

                "getPerAppUsage" ->
                    result.success(emptyList<Map<String, Any>>())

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

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            callChannelName
        ).setStreamHandler(object : EventChannel.StreamHandler {

            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                callEvents = events

                if (checkSelfPermission(Manifest.permission.READ_PHONE_STATE)
                    == PackageManager.PERMISSION_GRANTED
                ) {
                    startCallListener()
                } else {
                    callEvents?.success(
                        mapOf("state" to "PERMISSION_REQUIRED")
                    )
                }
            }

            override fun onCancel(arguments: Any?) {
                stopCallListener()
                callEvents = null
            }
        })
    }

    private fun startCallListener() {
        if (phoneListener != null) return

        if (checkSelfPermission(Manifest.permission.READ_PHONE_STATE)
            != PackageManager.PERMISSION_GRANTED
        ) {
            callEvents?.success(mapOf("state" to "PERMISSION_REQUIRED"))
            return
        }

        try {
            telephonyManager =
                getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager

            phoneListener = object : PhoneStateListener() {
                override fun onCallStateChanged(
                    state: Int,
                    phoneNumber: String?
                ) {
                    val status = when (state) {
                        TelephonyManager.CALL_STATE_RINGING -> "RINGING"
                        TelephonyManager.CALL_STATE_OFFHOOK -> "OFFHOOK"
                        else -> "IDLE"
                    }

                    callEvents?.success(mapOf("state" to status))
                }
            }

            @Suppress("DEPRECATION")
            telephonyManager?.listen(
                phoneListener,
                PhoneStateListener.LISTEN_CALL_STATE
            )
        } catch (_: Exception) {
            callEvents?.success(mapOf("state" to "UNAVAILABLE"))
        }
    }

    private fun stopCallListener() {
        try {
            @Suppress("DEPRECATION")
            telephonyManager?.listen(
                phoneListener,
                PhoneStateListener.LISTEN_NONE
            )
        } catch (_: Exception) {
        }

        phoneListener = null
        telephonyManager = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode == 1001) {
            if (grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            ) {
                startCallListener()
            } else {
                callEvents?.success(
                    mapOf("state" to "PERMISSION_REQUIRED")
                )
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

        if (checkSelfPermission(Manifest.permission.READ_PHONE_STATE)
            != PackageManager.PERMISSION_GRANTED
        ) {
            info["permissionRequired"] = true
            return info
        }

        try {
            val manager =
                getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager

            info["operator"] =
                manager.networkOperatorName?.takeIf { it.isNotBlank() }
                    ?: "Unknown"

            info["simOperator"] =
                manager.simOperatorName?.takeIf { it.isNotBlank() }
                    ?: "Unknown"

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                val subscriptions =
                    getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE)
                        as SubscriptionManager

                info["simCount"] =
                    subscriptions.activeSubscriptionInfoList?.size ?: 0
            }
        } catch (_: Exception) {
            info["operator"] = "Unknown"
        }

        return info
    }

    override fun onDestroy() {
        stopCallListener()
        super.onDestroy()
    }
}
