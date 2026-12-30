package ly.p2p.usdt_lyd_tracker

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var receiptChannel: MethodChannel? = null
    private val pendingSharedPaths = mutableListOf<String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val shared = ReceiptOcrHelper.copySharedUrisToCache(applicationContext, intent)
        if (shared.isNotEmpty()) {
            pendingSharedPaths.addAll(shared)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = ReceiptOcrHelper.copySharedUrisToCache(applicationContext, intent)
        if (shared.isNotEmpty()) {
            val channel = receiptChannel
            if (channel != null) {
                runOnUiThread {
                    channel.invokeMethod("onSharedImages", ArrayList(shared))
                }
            } else {
                pendingSharedPaths.addAll(shared)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LiveMonitorService.CHANNEL_NAME
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    LiveMonitorService.start(applicationContext)
                    result.success(true)
                }
                "stop" -> {
                    LiveMonitorService.stop(applicationContext)
                    result.success(true)
                }
                "isRunning" -> result.success(LiveMonitorService.isRunning)
                "updateNotification" -> {
                    val title = call.argument<String>("title") ?: "P2P ليبيا"
                    val body = call.argument<String>("body") ?: ""
                    LiveMonitorService.updateText(applicationContext, title, body)
                    result.success(true)
                }
                "setKeepScreenOn" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        val ocrChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ReceiptOcrHelper.CHANNEL_NAME
        )
        receiptChannel = ocrChannel
        ocrChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "scanImage" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_ARG", "Image path is required", null)
                        return@setMethodCallHandler
                    }
                    ReceiptOcrHelper.scanImage(
                        context = applicationContext,
                        imagePath = path,
                        onSuccess = { map -> runOnUiThread { result.success(map) } },
                        onError = { err -> runOnUiThread { result.error("OCR_ERROR", err, null) } }
                    )
                }
                "consumeSharedImages" -> {
                    val out = ArrayList(pendingSharedPaths)
                    pendingSharedPaths.clear()
                    result.success(out)
                }
                else -> result.notImplemented()
            }
        }

        val notifChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PriceNotificationListenerService.CHANNEL_NAME
        )
        PriceNotificationListenerService.onLiveNotification = { payload ->
            runOnUiThread {
                try {
                    notifChannel.invokeMethod("onPriceNotification", payload)
                } catch (_: Exception) {
                    PriceNotificationListenerService.enqueue(applicationContext, payload)
                }
            }
        }
        notifChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isPermissionGranted" -> {
                    result.success(
                        PriceNotificationListenerService.isPermissionGranted(applicationContext)
                    )
                }
                "openPermissionSettings" -> {
                    PriceNotificationListenerService.openPermissionSettings(applicationContext)
                    result.success(true)
                }
                "consumeBufferedNotifications" -> {
                    val items = PriceNotificationListenerService.consumeBuffered(applicationContext)
                    result.success(items)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        PriceNotificationListenerService.onLiveNotification = null
        super.onDestroy()
    }
}
