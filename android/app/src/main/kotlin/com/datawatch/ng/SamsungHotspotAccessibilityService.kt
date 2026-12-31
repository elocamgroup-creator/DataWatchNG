package com.datawatch.ng

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Optional, user-enabled helper. It only inspects Samsung/Android Settings
 * while a hotspot connected-devices screen is visible. It does not click,
 * change settings, inspect other apps, or perform background network scans.
 */
class SamsungHotspotAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.packageName?.toString() != "com.android.settings") return
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) return

        val root = rootInActiveWindow ?: return
        try {
            val texts = mutableListOf<String>()
            collectVisibleText(root, texts, 0)
            val normalized = texts.map { it.trim() }.filter { it.isNotEmpty() }
            val joined = normalized.joinToString(" ").lowercase()
            val connectedScreen = joined.contains("connected devices") &&
                (joined.contains("hotspot") || joined.contains("mobile hotspot"))
            if (!connectedScreen) return

            val ignored = setOf(
                "connected devices", "mobile hotspot", "hotspot",
                "connections", "settings", "back", "done", "more",
                "allowed devices", "allowed devices only", "add",
                "device name", "device", "connected", "disconnected",
                "turn on", "turn off", "on", "off"
            )
            val entries = normalized
                .filter { it.length in 2..80 && it.lowercase() !in ignored }
                .filterNot { it.contains("http", true) }
                .distinct()
                .take(20)
            getSharedPreferences("datawatch_hotspot_accessibility", MODE_PRIVATE)
                .edit()
                .putStringSet("visible_entries", entries.toSet())
                .putLong("captured_at", System.currentTimeMillis())
                .putBoolean("screen_matched", true)
                .apply()
        } catch (_: Exception) {
            // Settings UI differs by firmware; fail quietly without disrupting it.
        } finally {
            root.recycle()
        }
    }

    private fun collectVisibleText(node: AccessibilityNodeInfo?, output: MutableList<String>, depth: Int) {
        if (node == null || depth > 18 || output.size >= 100) return
        val text = node.text?.toString()
        if (!text.isNullOrBlank()) output.add(text)
        val description = node.contentDescription?.toString()
        if (!description.isNullOrBlank()) output.add(description)
        for (i in 0 until node.childCount) {
            collectVisibleText(node.getChild(i), output, depth + 1)
        }
    }

    override fun onInterrupt() = Unit
}
