package com.datawatch.ng

import android.Manifest
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.app.usage.NetworkStats
import android.app.usage.NetworkStatsManager
import android.net.TrafficStats
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.provider.CallLog
import android.telephony.PhoneStateListener
import android.telephony.SignalStrength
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
    private var signalStatus: String = "Unavailable"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->

            when (call.method) {
                "getTrafficSnapshot" -> {
                    // Read both mobile counters in one platform-channel round trip.
                    val rx = TrafficStats.getMobileRxBytes()
                    val tx = TrafficStats.getMobileTxBytes()
                    result.success(mapOf(
                        "rxBytes" to if (rx < 0) -1L else rx,
                        "txBytes" to if (tx < 0) -1L else tx
                    ))
                }

                "getTotalRxBytes" -> {
                    val value = TrafficStats.getMobileRxBytes()
                    result.success(if (value < 0) -1L else value)
                }

                "getTotalTxBytes" -> {
                    val value = TrafficStats.getMobileTxBytes()
                    result.success(if (value < 0) -1L else value)
                }

                "getNetworkInfo" -> result.success(getNetworkInfo())

                "openGuardianAccessControls" -> {
                    try {
                        val mode = call.argument<String>("mode") ?: "hotspot"
                        val intent = if (mode == "hotspot") {
                            Intent("android.settings.TETHER_SETTINGS")
                        } else {
                            Intent(Settings.ACTION_WIFI_SETTINGS)
                        }
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try {
                            startActivity(intent)
                        } catch (_: Exception) {
                            startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_UNAVAILABLE", e.message, null)
                    }
                }

                "openHotspotAccessibilitySettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ACCESSIBILITY_SETTINGS_UNAVAILABLE", e.message, null)
                    }
                }

                "isHotspotAccessibilityEnabled" -> {
                    val component = android.content.ComponentName(this, SamsungHotspotAccessibilityService::class.java)
                    val enabled = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
                        ?.split(':')
                        ?.any { it.equals(component.flattenToString(), ignoreCase = true) } == true
                    result.success(enabled)
                }

                "getHotspotAccessibilitySnapshot" -> {
                    val prefs = getSharedPreferences("datawatch_hotspot_accessibility", Context.MODE_PRIVATE)
                    result.success(mapOf(
                        "entries" to prefs.getStringSet("visible_entries", emptySet<String>())!!.toList(),
                        "capturedAt" to prefs.getLong("captured_at", 0L),
                        "screenMatched" to prefs.getBoolean("screen_matched", false)
                    ))
                }

                "getLocalNetworkDevices" -> {
                    val mode = call.argument<String>("mode") ?: "hotspot"
                    // Android 10 does not expose the tethered Soft AP client list
                    // to ordinary third-party apps. Never present the LAN ARP cache
                    // as a verified list of phone-hotspot clients.
                    if (mode == "hotspot") {
                        result.success(mapOf(
                            "devices" to emptyList<Map<String, String>>(),
                            "networkName" to "Phone hotspot",
                            "discoveryAvailable" to false,
                            "discoveryNote" to "Android does not grant ordinary apps access to this phone's hotspot Connected devices list. Open your phone's hotspot settings to view the real connected clients. DataWatchNG will not report an empty scan as proof that nobody is connected."
                        ))
                    } else {
                        Thread {
                            val devices = getLocalNetworkDevices()
                            runOnUiThread {
                                result.success(mapOf(
                                    "devices" to devices,
                                    "networkName" to getActiveNetworkLabel(),
                                    "discoveryAvailable" to true,
                                    "discoveryNote" to "Router discovery is best-effort using Android's visible neighbour cache. Some connected devices may not appear. Blocking must be completed in the router's own admin interface."
                                ))
                            }
                        }.start()
                    }
                }

                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1003)
                        result.success(false)
                    } else {
                        result.success(true)
                    }
                }

                "requestBalancePermission" -> {
                    if (checkSelfPermission(Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                    } else {
                        requestPermissions(arrayOf(Manifest.permission.CALL_PHONE), 1002)
                        result.success(false)
                    }
                }

                "checkAirtimeBalance" -> sendBalanceUssd("*310#", result)
                "checkDataBalance" -> sendDataBalanceUssd(result)

                "checkBalances" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                        result.error("UNSUPPORTED", "Automatic USSD balance checks require Android 8 or later.", null)
                    } else if (checkSelfPermission(Manifest.permission.CALL_PHONE) != PackageManager.PERMISSION_GRANTED) {
                        result.error("PERMISSION_REQUIRED", "Phone permission is required to request network balances.", null)
                    } else {
                        val baseManager = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                        val dataSubId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) SubscriptionManager.getDefaultDataSubscriptionId() else SubscriptionManager.INVALID_SUBSCRIPTION_ID
                        val voiceSubId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) SubscriptionManager.getDefaultVoiceSubscriptionId() else SubscriptionManager.INVALID_SUBSCRIPTION_ID
                        val dataManager = if (dataSubId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) baseManager.createForSubscriptionId(dataSubId) else baseManager
                        val voiceManager = if (voiceSubId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) baseManager.createForSubscriptionId(voiceSubId) else baseManager
                        val handler = Handler(Looper.getMainLooper())
                        try {
                            voiceManager.sendUssdRequest("*310#", object : TelephonyManager.UssdResponseCallback() {
                                override fun onReceiveUssdResponse(manager: TelephonyManager, request: String, response: CharSequence) {
                                    val airtime = response.toString()
                                    try {
                                        dataManager.sendUssdRequest("*323#", object : TelephonyManager.UssdResponseCallback() {
                                            override fun onReceiveUssdResponse(manager2: TelephonyManager, request2: String, response2: CharSequence) {
                                                result.success(mapOf("airtime" to airtime, "data" to response2.toString()))
                                            }
                                            override fun onReceiveUssdResponseFailed(manager2: TelephonyManager, request2: String, failureCode: Int) {
                                                result.success(mapOf("airtime" to airtime, "data" to "Data balance unavailable (USSD error $failureCode)"))
                                            }
                                        }, handler)
                                    } catch (error: Exception) {
                                        result.success(mapOf("airtime" to airtime, "data" to "Data balance unavailable: ${error.message ?: "USSD error"}"))
                                    }
                                }
                                override fun onReceiveUssdResponseFailed(manager: TelephonyManager, request: String, failureCode: Int) {
                                    result.success(mapOf("airtime" to "Airtime balance unavailable (USSD error $failureCode)", "data" to "Data balance not checked"))
                                }
                            }, handler)
                        } catch (error: Exception) {
                            result.error("USSD_FAILED", error.message ?: "The network could not return the balance.", null)
                        }
                    }
                }

                "stopCallMonitoring" -> {
                    stopCallListener()
                    result.success(true)
                }

                "requestPhonePermission" -> {
                    val phoneGranted = checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED
                    val callLogGranted = checkSelfPermission(Manifest.permission.READ_CALL_LOG) == PackageManager.PERMISSION_GRANTED
                    if (!phoneGranted || !callLogGranted) {
                        val requested = mutableListOf<String>()
                        if (!phoneGranted) requested.add(Manifest.permission.READ_PHONE_STATE)
                        if (!callLogGranted) requested.add(Manifest.permission.READ_CALL_LOG)
                        requestPermissions(requested.toTypedArray(), 1001)
                    }
                    if (phoneGranted) startCallListener()
                    result.success(phoneGranted && callLogGranted)
                }

                "getLatestOutgoingCall" -> {
                    if (checkSelfPermission(Manifest.permission.READ_CALL_LOG) != PackageManager.PERMISSION_GRANTED) {
                        result.error("PERMISSION_REQUIRED", "Allow call history access to read the connected outgoing-call duration.", null)
                    } else {
                        val after = call.argument<Long>("after") ?: 0L
                        val cursor = contentResolver.query(
                            CallLog.Calls.CONTENT_URI,
                            arrayOf(CallLog.Calls.TYPE, CallLog.Calls.DATE, CallLog.Calls.DURATION),
                            "${CallLog.Calls.TYPE} = ? AND ${CallLog.Calls.DATE} >= ?",
                            arrayOf(CallLog.Calls.OUTGOING_TYPE.toString(), after.toString()),
                            "${CallLog.Calls.DATE} DESC"
                        )
                        var details: Map<String, Any>? = null
                        cursor?.use {
                            if (it.moveToFirst()) {
                                details = mapOf(
                                    "durationSecs" to it.getLong(it.getColumnIndexOrThrow(CallLog.Calls.DURATION)),
                                    "date" to it.getLong(it.getColumnIndexOrThrow(CallLog.Calls.DATE))
                                )
                            }
                        }
                        result.success(details)
                    }
                }

                "openUsageSettings" -> {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(true)
                }

                "hasUsageAccess" -> result.success(hasUsageAccess())

                "getPerAppUsage" -> {
                    // Package enumeration and NetworkStats queries can be slow on some
                    // devices. Run them off the Android UI thread to prevent app hangs.
                    Thread {
                        val usage = getPerAppUsage()
                        runOnUiThread { result.success(usage) }
                    }.start()
                }

                "getPerAppUsageForRange" -> {
                    val startMs = call.argument<Number>("startMs")?.toLong()
                    val endMs = call.argument<Number>("endMs")?.toLong()
                    if (startMs == null || endMs == null || startMs >= endMs) {
                        result.error("INVALID_RANGE", "A valid report date range is required.", null)
                    } else {
                        Thread {
                            val usage = getPerAppUsageForRange(startMs, endMs)
                            runOnUiThread { result.success(usage) }
                        }.start()
                    }
                }

                "resetAppUsageBaseline" -> {
                    val baseline = System.currentTimeMillis()
                    getSharedPreferences("datawatch_app_usage", Context.MODE_PRIVATE)
                        .edit().putLong("baseline_ms", baseline).apply()
                    result.success(baseline)
                }

                "resetBackgroundMonitoringSession" -> {
                    val rx = TrafficStats.getMobileRxBytes()
                    val tx = TrafficStats.getMobileTxBytes()
                    if (rx < 0 || tx < 0) {
                        result.success(false)
                    } else {
                        getSharedPreferences("datawatch_monitoring", Context.MODE_PRIVATE).edit()
                            .putLong("session_base_rx", rx)
                            .putLong("session_base_tx", tx)
                            .putLong("session_start_time", android.os.SystemClock.elapsedRealtime())
                            .putLong("background_rx_total", 0L)
                            .putLong("background_tx_total", 0L)
                            .putLong("last_sample_time", System.currentTimeMillis())
                            .apply()
                        result.success(true)
                    }
                }

                "getBackgroundUsage" -> {
                    val prefs = getSharedPreferences("datawatch_monitoring", Context.MODE_PRIVATE)
                    result.success(
                        mapOf(
                            "rxBytes" to prefs.getLong("background_rx_total", 0L),
                            "txBytes" to prefs.getLong("background_tx_total", 0L),
                            "lastSampleTime" to prefs.getLong("last_sample_time", 0L)
                        )
                    )
                }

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

                "setBlockedApps" -> {
                    val packages = (call.argument<List<String>>("packages") ?: emptyList()).toSet()
                    getSharedPreferences("guardian_settings", Context.MODE_PRIVATE)
                        .edit().putStringSet("blocked_packages", packages.toMutableSet()).apply()

                    if (packages.isEmpty()) {
                        stopGuardianService()
                        result.success("stopped")
                    } else {
                        val permissionIntent = VpnService.prepare(this)
                        if (permissionIntent != null) {
                            startActivityForResult(permissionIntent, 2002)
                            result.success("permission_required")
                        } else {
                            startGuardianService(reconfigure = true)
                            result.success("starting")
                        }
                    }
                }

                "getBlockedApps" -> {
                    val packages = getSharedPreferences("guardian_settings", Context.MODE_PRIVATE)
                        .getStringSet("blocked_packages", mutableSetOf<String>()) ?: mutableSetOf<String>()
                    result.success(packages.toList())
                }

                "stopGuardian" -> {
                    stopGuardianService()
                    result.success(true)
                }

                "isGuardianActive" -> result.success(NetworkGuardianService.isRunning)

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

    private fun sendDataBalanceUssd(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            result.error("UNSUPPORTED", "Requires Android 8 or later.", null)
            return
        }
        if (checkSelfPermission(Manifest.permission.CALL_PHONE) != PackageManager.PERMISSION_GRANTED) {
            result.error("PERMISSION_REQUIRED", "Phone permission is required.", null)
            return
        }
        try {
            val base = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
            val subId = SubscriptionManager.getDefaultDataSubscriptionId()
            val manager = if (subId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
                base.createForSubscriptionId(subId)
            } else {
                base
            }
            val operator = ((manager.simOperatorName ?: "") + " " +
                (manager.networkOperatorName ?: "")).lowercase()
            val code = when {
                operator.contains("mtn") -> "*323*4#"
                operator.contains("airtel") -> "*323*1#"
                operator.contains("glo") -> "*323*0#"
                operator.contains("9mobile") || operator.contains("t2") ||
                    operator.contains("etisalat") -> "*323#"
                else -> "*323#"
            }
            sendBalanceUssd(code, result)
        } catch (error: Exception) {
            result.error("USSD_FAILED", error.message ?: "Could not detect the active data network.", null)
        }
    }

    private fun sendBalanceUssd(code: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) { result.error("UNSUPPORTED", "Requires Android 8 or later.", null); return }
        if (checkSelfPermission(Manifest.permission.CALL_PHONE) != PackageManager.PERMISSION_GRANTED) { result.error("PERMISSION_REQUIRED", "Phone permission is required.", null); return }
        try {
            val base = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
            val subId = if (code == "*310#") SubscriptionManager.getDefaultVoiceSubscriptionId() else SubscriptionManager.getDefaultDataSubscriptionId()
            val manager = if (subId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) base.createForSubscriptionId(subId) else base
            manager.sendUssdRequest(code, object : TelephonyManager.UssdResponseCallback() {
                override fun onReceiveUssdResponse(manager: TelephonyManager, request: String, response: CharSequence) {
                    result.success(response.toString())
                }
                override fun onReceiveUssdResponseFailed(manager: TelephonyManager, request: String, failureCode: Int) {
                    if (code != "*310#") {
                        result.error("USSD_FAILED", "Data balance request failed (network error $failureCode).", null)
                        return
                    }
                    result.error("USSD_FAILED", "The network did not return an automatic airtime response. Check the USSD popup and enter the balance manually in Settings.", null)
                }
            }, Handler(Looper.getMainLooper()))
        } catch (error: Exception) {
            result.error("USSD_FAILED", error.message ?: "Network balance request failed.", null)
        }
    }

    private fun startGuardianService(reconfigure: Boolean = false) {
        val intent = Intent(this, NetworkGuardianService::class.java)
        if (reconfigure) intent.action = NetworkGuardianService.ACTION_START
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    private fun stopGuardianService() {
        if (NetworkGuardianService.isRunning) {
            val intent = Intent(this, NetworkGuardianService::class.java)
                .setAction(NetworkGuardianService.ACTION_STOP)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } else {
            stopService(Intent(this, NetworkGuardianService::class.java))
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 2002 && resultCode == RESULT_OK) {
            startGuardianService()
        }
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

                override fun onSignalStrengthsChanged(signalStrength: SignalStrength?) {
                    val level = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        signalStrength?.level ?: 0
                    } else {
                        val asu = signalStrength?.gsmSignalStrength ?: 99
                        when {
                            asu in 20..31 -> 4
                            asu in 15..19 -> 3
                            asu in 8..14 -> 2
                            asu in 1..7 -> 1
                            else -> 0
                        }
                    }
                    signalStatus = when (level) {
                        4 -> "Excellent"
                        3 -> "Good"
                        2 -> "Fair"
                        1 -> "Weak"
                        else -> "Very weak"
                    }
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
            val phoneGranted = checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED
            if (phoneGranted) startCallListener()
            else callEvents?.success(mapOf("state" to "PERMISSION_REQUIRED"))
        } else if (requestCode == 1002 || requestCode == 1003) {
            // The user can tap the relevant balance button again after granting permission.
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

    private fun getInstalledLaunchableApps(): List<Map<String, Any>> {
        // Include installed user and system packages, not only apps with a launcher icon.
        // QUERY_ALL_PACKAGES in the manifest is required for a complete device inventory
        // on Android 11+; Android may still hide protected/system packages.
        @Suppress("DEPRECATION")
        val installed = packageManager.getInstalledApplications(PackageManager.GET_META_DATA)
        return installed.mapNotNull { appInfo ->
            val pkg = appInfo.packageName ?: return@mapNotNull null
            if (pkg == packageName) return@mapNotNull null
            val label = try {
                packageManager.getApplicationLabel(appInfo).toString()
            } catch (_: Exception) {
                pkg
            }
            val sharedCount = packageManager.getPackagesForUid(appInfo.uid)?.distinct()?.size ?: 1
            mapOf(
                "uid" to appInfo.uid,
                "packageName" to pkg,
                "appName" to label,
                "sharedUid" to (sharedCount > 1),
                "sharedUidPackages" to sharedCount,
                "systemApp" to ((appInfo.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0)
            )
        }.distinctBy { it["packageName"] as String }
            .sortedBy { (it["appName"] as String).lowercase() }
    }

    private fun getPerAppUsage(): Map<String, Any> {
        val installedApps = getInstalledLaunchableApps()
        if (!hasUsageAccess()) {
            return mapOf(
                "available" to true,
                "usageAvailable" to false,
                "reason" to "USAGE_ACCESS_REQUIRED",
                "periodDays" to 30,
                "apps" to installedApps.map { app ->
                    app + mapOf("rxBytes" to 0L, "txBytes" to 0L, "totalBytes" to 0L,
                        "sharedUidPackages" to (packageManager.getPackagesForUid(app["uid"] as Int)?.distinct()?.size ?: 1))
                }
            )
        }

        return try {
            val statsManager =
                getSystemService(Context.NETWORK_STATS_SERVICE) as NetworkStatsManager

            val end = System.currentTimeMillis()
            val prefs = getSharedPreferences("datawatch_app_usage", Context.MODE_PRIVATE)
            val savedBaseline = prefs.getLong("baseline_ms", 0L)
            val defaultBaseline = end - (30L * 24 * 60 * 60 * 1000)
            val baseline = if (savedBaseline > 0L) savedBaseline else defaultBaseline.also {
                prefs.edit().putLong("baseline_ms", it).apply()
            }
            val start = baseline.coerceIn(end - (30L * 24 * 60 * 60 * 1000), end)

            val stats = statsManager.querySummary(
                ConnectivityManager.TYPE_MOBILE, null, start, end
            )
            val totals = mutableMapOf<Int, Pair<Long, Long>>()
            val bucket = NetworkStats.Bucket()
            while (stats.hasNextBucket()) {
                if (!stats.getNextBucket(bucket)) break
                val uid = bucket.uid
                if (uid < 0 || uid == Process.myUid()) continue
                val previous = totals[uid] ?: Pair(0L, 0L)
                totals[uid] = Pair(previous.first + bucket.rxBytes, previous.second + bucket.txBytes)
            }
            stats.close()

            val apps = installedApps.map { app ->
                val uid = app["uid"] as Int
                val bytes = totals[uid] ?: Pair(0L, 0L)
                val sharedPackages = packageManager.getPackagesForUid(uid)?.distinct() ?: listOf(app["packageName"] as String)
                app + mapOf(
                    "rxBytes" to bytes.first,
                    "txBytes" to bytes.second,
                    "totalBytes" to (bytes.first + bytes.second),
                    "sharedUid" to (sharedPackages.size > 1),
                    "sharedUidPackages" to sharedPackages.size
                )
            }
            mapOf(
                "available" to true,
                "usageAvailable" to true,
                "periodDays" to (((end - start + 86_399_999L) / 86_400_000L).toInt().coerceAtLeast(1)),
                "apps" to apps
            )
        } catch (_: SecurityException) {
            mapOf(
                "available" to true,
                "usageAvailable" to false,
                "reason" to "ACCESS_DENIED",
                "periodDays" to 30,
                "apps" to installedApps.map { it + mapOf("rxBytes" to 0L, "txBytes" to 0L, "totalBytes" to 0L) }
            )
        } catch (_: Exception) {
            mapOf(
                "available" to true,
                "usageAvailable" to false,
                "reason" to "STATISTICS_UNAVAILABLE",
                "periodDays" to 30,
                "apps" to installedApps.map { it + mapOf("rxBytes" to 0L, "txBytes" to 0L, "totalBytes" to 0L) }
            )
        }
    }

    private fun getPerAppUsageForRange(startMs: Long, endMs: Long): Map<String, Any> {
        val installedApps = getInstalledLaunchableApps()
        if (!hasUsageAccess()) {
            return mapOf("available" to true, "usageAvailable" to false,
                "reason" to "USAGE_ACCESS_REQUIRED", "periodDays" to 0,
                "apps" to installedApps.map { app ->
                    app + mapOf("rxBytes" to 0L, "txBytes" to 0L, "totalBytes" to 0L)
                })
        }
        return try {
            val statsManager = getSystemService(Context.NETWORK_STATS_SERVICE) as NetworkStatsManager
            val stats = statsManager.querySummary(
                ConnectivityManager.TYPE_MOBILE, null, startMs, endMs
            )
            val totals = mutableMapOf<Int, Pair<Long, Long>>()
            val bucket = NetworkStats.Bucket()
            while (stats.hasNextBucket()) {
                if (!stats.getNextBucket(bucket)) break
                val uid = bucket.uid
                if (uid < 0 || uid == Process.myUid()) continue
                val previous = totals[uid] ?: Pair(0L, 0L)
                totals[uid] = Pair(previous.first + bucket.rxBytes, previous.second + bucket.txBytes)
            }
            stats.close()
            val apps = installedApps.map { app ->
                val uid = app["uid"] as Int
                val bytes = totals[uid] ?: Pair(0L, 0L)
                val sharedPackages = packageManager.getPackagesForUid(uid)?.distinct()
                    ?: listOf(app["packageName"] as String)
                app + mapOf(
                    "rxBytes" to bytes.first, "txBytes" to bytes.second,
                    "totalBytes" to (bytes.first + bytes.second),
                    "sharedUid" to (sharedPackages.size > 1),
                    "sharedUidPackages" to sharedPackages.size
                )
            }
            mapOf("available" to true, "usageAvailable" to true,
                "periodDays" to (((endMs - startMs + 86_399_999L) / 86_400_000L)
                    .toInt().coerceAtLeast(1)), "apps" to apps)
        } catch (_: SecurityException) {
            mapOf("available" to true, "usageAvailable" to false,
                "reason" to "ACCESS_DENIED", "periodDays" to 0, "apps" to emptyList<Map<String, Any>>())
        } catch (_: Exception) {
            mapOf("available" to true, "usageAvailable" to false,
                "reason" to "STATISTICS_UNAVAILABLE", "periodDays" to 0, "apps" to emptyList<Map<String, Any>>())
        }
    }

    private fun getLocalNetworkDevices(): List<Map<String, String>> {
        return try {
            val arpFile = java.io.File("/proc/net/arp")
            if (!arpFile.canRead()) return emptyList()
            arpFile.readLines().drop(1).mapNotNull { line ->
                val columns = line.trim().split(Regex("\\s+"))
                if (columns.size < 6) return@mapNotNull null
                val ip = columns[0]
                val flags = columns[2]
                val mac = columns[3].lowercase()
                val iface = columns[5]
                if (flags == "0x0" || mac == "00:00:00:00:00:00" ||
                    !ip.matches(Regex("\\d{1,3}(\\.\\d{1,3}){3}"))) {
                    return@mapNotNull null
                }
                val resolvedName = try {
                    val host = java.net.InetAddress.getByName(ip).canonicalHostName
                    if (host.isNotBlank() && host != ip && !host.matches(Regex("\\d{1,3}(\\.\\d{1,3}){3}"))) {
                        host.substringBefore('.').replace('-', ' ').replace('_', ' ')
                            .split(' ').joinToString(" ") { part ->
                                part.replaceFirstChar { ch -> ch.uppercase() }
                            }
                    } else {
                        "Device name unavailable"
                    }
                } catch (_: Exception) {
                    "Device name unavailable"
                }
                mapOf(
                    "ip" to ip,
                    "mac" to mac,
                    "name" to resolvedName,
                    "interface" to iface
                )
            }.distinctBy { it["mac"] ?: it["ip"] ?: "" }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun getActiveNetworkLabel(): String {
        return try {
            val connectivity = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = connectivity.activeNetwork
            val properties = if (network != null) connectivity.getLinkProperties(network) else null
            val iface = properties?.interfaceName
            if (!iface.isNullOrBlank()) "Active network interface: $iface"
            else "Active network connected"
        } catch (_: Exception) {
            "Network name unavailable"
        }
    }

    private fun getNetworkInfo(): Map<String, Any> {
        val info = mutableMapOf<String, Any>(
            "operator" to "Unknown",
            "simOperator" to "Unknown",
            "simCount" to 0,
            "dataSim" to "Unknown",
            "signal" to signalStatus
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

            // Read signal level on demand instead of registering the Android 10
            // PhoneStateListener signal callback, which crashed on some Samsung devices.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val level = manager.signalStrength?.level
                if (level != null) {
                    info["signal"] = when (level) {
                        4 -> "Excellent"
                        3 -> "Good"
                        2 -> "Fair"
                        1 -> "Weak"
                        else -> "Very weak"
                    }
                }
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                val subscriptions =
                    getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE)
                        as SubscriptionManager

                val active = subscriptions.activeSubscriptionInfoList ?: emptyList()
                info["simCount"] = active.size

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    val dataSubId =
                        SubscriptionManager.getDefaultDataSubscriptionId()

                    val dataSim = active.firstOrNull {
                        it.subscriptionId == dataSubId
                    }

                    if (dataSim != null) {
                        info["dataSim"] =
                            dataSim.displayName?.toString()?.takeIf { it.isNotBlank() }
                                ?: "SIM ${dataSim.simSlotIndex + 1}"

                        val dataManager =
                            manager.createForSubscriptionId(dataSubId)

                        info["operator"] =
                            dataManager.networkOperatorName?.takeIf { it.isNotBlank() }
                                ?: "Unknown"

                        info["simOperator"] =
                            dataManager.simOperatorName?.takeIf { it.isNotBlank() }
                                ?: "Unknown"
                    }
                }
            }
        } catch (_: SecurityException) {
            info["permissionRequired"] = true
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
