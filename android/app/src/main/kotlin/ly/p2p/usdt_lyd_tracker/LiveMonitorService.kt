package ly.p2p.usdt_lyd_tracker

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class LiveMonitorService : Service() {

    private var headlessEngine: FlutterEngine? = null

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        ensureChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: DEFAULT_TITLE
                val body = intent.getStringExtra(EXTRA_BODY) ?: DEFAULT_BODY
                val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.notify(NOTIFICATION_ID, buildNotification(title, body))
                return START_STICKY
            }
        }

        val notification = buildNotification(DEFAULT_TITLE, DEFAULT_BODY)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        ensureHeadlessEngine()
        return START_STICKY
    }

    private fun ensureHeadlessEngine() {
        if (headlessEngine != null) return
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)

        val engine = FlutterEngine(applicationContext)
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateNotification" -> {
                        val title = call.argument<String>("title") ?: DEFAULT_TITLE
                        val body = call.argument<String>("body") ?: DEFAULT_BODY
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        manager.notify(NOTIFICATION_ID, buildNotification(title, body))
                        result.success(true)
                    }
                    "stop" -> {
                        stopForeground(STOP_FOREGROUND_REMOVE)
                        stopSelf()
                        result.success(true)
                    }
                    "isRunning" -> result.success(isRunning)
                    else -> result.notImplemented()
                }
            }

        val entrypoint = DartExecutor.DartEntrypoint(
            loader.findAppBundlePath(),
            "liveMonitorMain"
        )
        engine.dartExecutor.executeDartEntrypoint(entrypoint)
        headlessEngine = engine
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "مراقبة الأسعار المباشرة",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "إشعار صامت لتحديث ومراقبة تنبيهات أسعار USDT/LYD كل دقيقة"
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(title: String, body: String): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val stopIntent = Intent(this, LiveMonitorService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(
            this,
            1,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setOngoing(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setContentIntent(pendingIntent)
            .addAction(0, "إيقاف", stopPending)
            .build()
    }

    override fun onDestroy() {
        isRunning = false
        headlessEngine?.destroy()
        headlessEngine = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val CHANNEL_NAME = "ly.p2p.usdt_lyd_tracker/monitor"
        private const val CHANNEL_ID = "p2p_live_monitor"
        private const val NOTIFICATION_ID = 9001
        private const val DEFAULT_TITLE = "P2P ليبيا • مراقبة فورية نشطة"
        private const val DEFAULT_BODY = "جارٍ متابعة أسعار USDT/LYD كل دقيقة..."

        const val ACTION_STOP = "ly.p2p.usdt_lyd_tracker.STOP_MONITOR"
        const val ACTION_UPDATE = "ly.p2p.usdt_lyd_tracker.UPDATE_MONITOR"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"

        @Volatile
        var isRunning: Boolean = false

        fun start(context: Context) {
            val intent = Intent(context, LiveMonitorService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            if (!isRunning) return
            val intent = Intent(context, LiveMonitorService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }

        fun updateText(context: Context, title: String, body: String) {
            if (!isRunning) return
            val intent = Intent(context, LiveMonitorService::class.java).apply {
                action = ACTION_UPDATE
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
            }
            context.startService(intent)
        }
    }
}
