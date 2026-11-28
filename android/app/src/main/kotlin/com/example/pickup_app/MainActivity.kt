package com.example.pickup_app

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

class MainActivity : FlutterActivity() {
    private val WEBVIEW_HOOK_CHANNEL = "com.example.pickup_app/webview_hook"
    private val POWER_CHANNEL = "com.example.pickup_app/power"
    private val LOCAL_CAPTURE_CHANNEL = "com.example.pickup_app/local_capture"
    private val LOCAL_CAPTURE_EVENTS = "com.example.pickup_app/local_capture_events"
    private val REQ_SMS_PERMISSIONS = 4102

    private var pendingSmsPermissionResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // WebView 原生桥接：document-start JS 注入 + 保留安全属性的 Cookie 写入
        val hookChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WEBVIEW_HOOK_CHANNEL)
        hookChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setCookie" -> {
                    val url = call.argument<String>("url")
                    val cookie = call.argument<String>("cookie")
                    if (url != null && cookie != null) {
                        try {
                            val cm = android.webkit.CookieManager.getInstance()
                            val flush = call.argument<Boolean>("flush") ?: true
                            cm.setCookie(url, cookie)
                            if (flush) cm.flush()
                            result.success(true)
                        } catch (e: Throwable) {
                            android.util.Log.w("PddHook", "setCookie failed: $e")
                            result.success(false)
                        }
                    } else {
                        result.error("INVALID_ARGS", "url and cookie required", null)
                    }
                }
                "flushCookies" -> {
                    android.webkit.CookieManager.getInstance().flush()
                    result.success(true)
                }
                "installDocumentStartHook" -> {
                    val identifier = (call.argument<Number>("identifier"))?.toLong()
                    val script = call.argument<String>("script")
                    val origins = call.argument<List<String>>("origins") ?: emptyList<String>()

                    if (identifier != null && script != null) {
                        try {
                            val webView = WebViewFlutterAndroidExternalApi.getWebView(flutterEngine, identifier)
                            if (webView != null && WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
                                WebViewCompat.addDocumentStartJavaScript(
                                    webView,
                                    script,
                                    origins.toSet()
                                )
                                android.util.Log.i("PddHook", "Successfully installed document-start script on webview $identifier")
                                result.success(true)
                            } else {
                                android.util.Log.w("PddHook", "WebView null or DOCUMENT_START_SCRIPT unsupported on webview $identifier")
                                result.success(false)
                            }
                        } catch (e: Throwable) {
                            android.util.Log.e("PddHook", "Error installing document-start script: $e")
                            result.success(false)
                        }
                    } else {
                        result.error("INVALID_ARGS", "identifier and script required", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // 电池优化豁免：状态查询 + 系统授权弹窗（保活设置页使用）
        val powerChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, POWER_CHANNEL)
        powerChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isIgnoringBatteryOptimizations" -> result.success(isIgnoringBatteryOptimizations())
                "requestIgnoreBatteryOptimizations" -> {
                    if (!isIgnoringBatteryOptimizations()) {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName")
                                )
                            )
                        } catch (_: Throwable) {
                            try {
                                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                            } catch (_: Throwable) {}
                        }
                    }
                    result.success(isIgnoringBatteryOptimizations())
                }
                else -> result.notImplemented()
            }
        }

        // 免 Root 本地短信与通知栏监听通道
        val captureChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCAL_CAPTURE_CHANNEL)
        captureChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPermissionStatus" -> {
                    result.success(
                        mapOf(
                            "smsGranted" to hasSmsPermissions(),
                            "notificationListenerEnabled" to isNotificationListenerEnabled()
                        )
                    )
                }
                "requestSmsPermission" -> {
                    if (hasSmsPermissions()) {
                        result.success(true)
                    } else {
                        pendingSmsPermissionResult?.success(false)
                        pendingSmsPermissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(
                                Manifest.permission.READ_SMS,
                                Manifest.permission.RECEIVE_SMS
                            ),
                            REQ_SMS_PERMISSIONS
                        )
                    }
                }
                "openNotificationListenerSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "setCapturePrefs" -> {
                    val smsEnabled = call.argument<Boolean>("smsEnabled") ?: false
                    val notifEnabled = call.argument<Boolean>("notifEnabled") ?: false
                    LocalCaptureStore.setCapturePrefs(applicationContext, smsEnabled, notifEnabled)
                    result.success(true)
                }
                "drainPendingCaptures" -> {
                    result.success(LocalCaptureStore.drain(applicationContext))
                }
                "scanRecentSms" -> {
                    val days = (call.argument<Number>("days") ?: 7).toInt().coerceIn(1, 30)
                    if (!hasSmsPermissions()) {
                        result.success(emptyList<Map<String, Any>>())
                    } else {
                        result.success(scanRecentPickupSms(days))
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, LOCAL_CAPTURE_EVENTS)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    LocalCaptureStore.liveListener = { payload ->
                        mainHandler.post {
                            try {
                                events?.success(payload)
                            } catch (_: Throwable) {
                            }
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    LocalCaptureStore.liveListener = null
                }
            })
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_SMS_PERMISSIONS) {
            val granted = hasSmsPermissions()
            pendingSmsPermissionResult?.success(granted)
            pendingSmsPermissionResult = null
        }
    }

    private fun hasSmsPermissions(): Boolean {
        val read = ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) ==
            PackageManager.PERMISSION_GRANTED
        val receive = ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) ==
            PackageManager.PERMISSION_GRANTED
        return read && receive
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            ?: return false
        val expected = ComponentName(this, PickupNotificationListenerService::class.java).flattenToString()
        return flat.split(":").any {
            it.equals(expected, ignoreCase = true) || it.contains(packageName)
        }
    }

    private fun scanRecentPickupSms(days: Int): List<Map<String, Any>> {
        val out = ArrayList<Map<String, Any>>()
        val cutoff = System.currentTimeMillis() - days.toLong() * 24L * 60L * 60L * 1000L
        try {
            val cursor = contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                arrayOf(
                    Telephony.Sms.ADDRESS,
                    Telephony.Sms.BODY,
                    Telephony.Sms.DATE
                ),
                "${Telephony.Sms.DATE} >= ?",
                arrayOf(cutoff.toString()),
                "${Telephony.Sms.DATE} DESC"
            )
            cursor?.use {
                val addrIdx = it.getColumnIndex(Telephony.Sms.ADDRESS)
                val bodyIdx = it.getColumnIndex(Telephony.Sms.BODY)
                val dateIdx = it.getColumnIndex(Telephony.Sms.DATE)
                var inspected = 0
                while (it.moveToNext() && inspected < 300 && out.size < 80) {
                    inspected++
                    val sender = if (addrIdx >= 0) it.getString(addrIdx).orEmpty() else ""
                    val body = if (bodyIdx >= 0) it.getString(bodyIdx).orEmpty() else ""
                    val ts = if (dateIdx >= 0) it.getLong(dateIdx) else System.currentTimeMillis()
                    if (LocalCaptureStore.isPickupCandidate(sender, body)) {
                        out.add(
                            mapOf(
                                "channel" to "sms",
                                "sender" to sender,
                                "body" to body,
                                "timestamp" to ts
                            )
                        )
                    }
                }
            }
        } catch (e: Throwable) {
            android.util.Log.w("JuheSms", "scanRecentPickupSms failed: ${e.javaClass.simpleName}")
        }
        return out
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        val pm = getSystemService(POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }
}
