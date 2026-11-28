package com.example.pickup_app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * 纯本地短信与通知栏取件候选队列（零联网，严格关键词预过滤，不保存无关隐私文本）。
 */
object LocalCaptureStore {
    private const val PREFS_NAME = "juhe_local_capture"
    private const val KEY_QUEUE = "pending_events"
    private const val KEY_SMS_ENABLED = "sms_enabled"
    private const val KEY_NOTIF_ENABLED = "notif_enabled"
    private const val MAX_QUEUE = 60

    @Volatile
    var liveListener: ((Map<String, Any>) -> Unit)? = null

    private val positiveKeywords = arrayOf(
        "取件码", "取货码", "提货码", "签收码", "校验码", "开箱码",
        "菜鸟驿站", "多多驿站", "拼多多驿站", "丰巢", "顺丰", "兔喜",
        "妈妈驿站", "快递柜", "驿站", "自提柜", "自提点", "代收点",
        "快递超市", "熊猫快收", "近邻宝", "速递易", "蓝店", "蜜罐",
        "京东快递", "京东便民柜", "驿收发", "包裹已到", "快件已到",
        "已存入", "已放至", "凭码取件"
    )

    fun isSmsEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_SMS_ENABLED, false)
    }

    fun isNotifEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_NOTIF_ENABLED, false)
    }

    fun setCapturePrefs(context: Context, smsEnabled: Boolean, notifEnabled: Boolean) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_SMS_ENABLED, smsEnabled)
            .putBoolean(KEY_NOTIF_ENABLED, notifEnabled)
            .apply()
    }

    fun isPickupCandidate(sender: String, body: String): Boolean {
        val combined = "$sender $body"
        if (combined.length < 6) return false
        return positiveKeywords.any { combined.contains(it) }
    }

    @Synchronized
    fun enqueue(
        context: Context,
        channel: String,
        sender: String,
        body: String,
        timestampMs: Long
    ) {
        if (!isPickupCandidate(sender, body)) return

        val payloadMap = mapOf<String, Any>(
            "channel" to channel,
            "sender" to sender,
            "body" to body,
            "timestamp" to timestampMs
        )

        // 若前台监听已连接，直接实时推给 Flutter；否则写入本地待消费队列
        val listener = liveListener
        if (listener != null) {
            try {
                listener.invoke(payloadMap)
                return
            } catch (_: Throwable) {
            }
        }

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Throwable) {
            JSONArray()
        }

        val item = JSONObject().apply {
            put("channel", channel)
            put("sender", sender)
            put("body", body)
            put("timestamp", timestampMs)
        }
        arr.put(item)

        val trimmed = JSONArray()
        val start = if (arr.length() > MAX_QUEUE) arr.length() - MAX_QUEUE else 0
        for (i in start until arr.length()) {
            trimmed.put(arr.get(i))
        }
        prefs.edit().putString(KEY_QUEUE, trimmed.toString()).apply()
    }

    @Synchronized
    fun drain(context: Context): List<Map<String, Any>> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Throwable) {
            JSONArray()
        }
        if (arr.length() == 0) return emptyList()

        val out = ArrayList<Map<String, Any>>(arr.length())
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            out.add(
                mapOf(
                    "channel" to obj.optString("channel", "notification"),
                    "sender" to obj.optString("sender", ""),
                    "body" to obj.optString("body", ""),
                    "timestamp" to obj.optLong("timestamp", System.currentTimeMillis())
                )
            )
        }
        prefs.edit().putString(KEY_QUEUE, "[]").apply()
        return out
    }
}
