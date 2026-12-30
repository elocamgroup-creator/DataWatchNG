package com.datawatch.ng

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Reads only balance-like text from phone/USSD system windows.
 * It does not log keystrokes, inspect other app windows, or retain general screen content.
 */
class UssdBalanceAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val sourcePackage = event.packageName?.toString()?.lowercase() ?: return
        val allowedWindow = listOf(
            "phone", "dialer", "telecom", "ussd", "telephony", "incallui", "systemui"
        ).any { sourcePackage.contains(it) }
        if (!allowedWindow) return
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) return

        val root = rootInActiveWindow ?: return
        val activeWindowPackage = root.packageName?.toString()?.lowercase() ?: return
        if (!listOf("phone", "dialer", "telecom", "ussd", "telephony", "incallui", "systemui")
                .any { activeWindowPackage.contains(it) }) return
        val pieces = mutableListOf<String>()
        collectVisibleText(root, pieces, 0)
        val candidate = pieces.joinToString(" ").replace(Regex("\\s+"), " ").trim()
        if (candidate.isBlank() || candidate.length > 1200) return

        val balanceWords = Regex("(airtime|main\\s+balance|account\\s+balance|available\\s+balance|current\\s+balance|your\\s+balance|balance|credit)", RegexOption.IGNORE_CASE)
        val amount = Regex("(₦|NGN|\\bN\\s*)?\\d[\\d,]*(?:\\.\\d{1,2})?", RegexOption.IGNORE_CASE)
        if (!balanceWords.containsMatchIn(candidate) || !amount.containsMatchIn(candidate)) return

        getSharedPreferences("ussd_balance_capture", MODE_PRIVATE).edit()
            .putString("captured_text", candidate)
            .putLong("captured_at", System.currentTimeMillis())
            .apply()
    }

    private fun collectVisibleText(node: AccessibilityNodeInfo?, output: MutableList<String>, depth: Int) {
        if (node == null || depth > 18 || output.size >= 100) return
        node.text?.toString()?.takeIf { it.isNotBlank() }?.let(output::add)
        node.contentDescription?.toString()?.takeIf { it.isNotBlank() }?.let(output::add)
        for (index in 0 until node.childCount) {
            collectVisibleText(node.getChild(index), output, depth + 1)
            if (output.size >= 100) break
        }
    }

    override fun onInterrupt() = Unit
}
