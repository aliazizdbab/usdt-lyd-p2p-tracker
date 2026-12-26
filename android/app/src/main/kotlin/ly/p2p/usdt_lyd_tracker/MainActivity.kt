package ly.p2p.usdt_lyd_tracker

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
    }
}
