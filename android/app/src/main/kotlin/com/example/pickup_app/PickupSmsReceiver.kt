package com.example.pickup_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * 免 Root 本地短信取件码广播接收器。
 *
 * 仅在用户主动授予短信权限且在设置页开启短信监听后生效；
 * 只处理包含快递/驿站/取件码关键词的短信，不落盘无关隐私短信。
 */
class PickupSmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        if (!LocalCaptureStore.isSmsEnabled(context.applicationContext)) return

        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        if (messages.isEmpty()) return

        val sender = messages.firstOrNull()?.displayOriginatingAddress.orEmpty()
        val body = buildString {
            for (msg in messages) {
                append(msg.displayMessageBody ?: "")
            }
        }.trim()
        val timestamp = messages.firstOrNull()?.timestampMillis ?: System.currentTimeMillis()

        if (body.isNotEmpty()) {
            LocalCaptureStore.enqueue(
                context = context.applicationContext,
                channel = "sms",
                sender = sender,
                body = body,
                timestampMs = timestamp
            )
        }
    }
}
