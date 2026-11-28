package com.example.pickup_app

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * 免 Root 系统通知栏取件码本地监听器。
 *
 * 仅在用户主动授权通知使用权且在设置页开启开关后生效；
 * 严格跳过自身通知，仅放行包含快递/驿站关键词的文本，全程本地处理。
 */
class PickupNotificationListenerService : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        if (!LocalCaptureStore.isNotifEnabled(applicationContext)) return
        // 忽略本应用自身发出的到件提醒，防止自循环
        if (sbn.packageName == applicationContext.packageName) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val content = if (bigText.length >= text.length) bigText else text
        if (content.isEmpty() && title.isEmpty()) return

        val body = if (title.isNotEmpty() && !content.contains(title)) {
            "$title $content"
        } else {
            content.ifEmpty { title }
        }

        LocalCaptureStore.enqueue(
            context = applicationContext,
            channel = "notification",
            sender = title.ifEmpty { sbn.packageName ?: "" },
            body = body,
            timestampMs = if (sbn.postTime > 0) sbn.postTime else System.currentTimeMillis()
        )
    }
}
