package com.tramkien.hau

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.widget.RemoteViews

/**
 * Android 15+: bản xem trước trong danh sách chọn widget vẽ bằng giao diện thật với lịch của người dùng (giống iOS).
 * Chưa đăng nhập thì gỡ bản xem trước để launcher dùng lại ảnh tĩnh previewImage.
 * Hệ thống giới hạn số lần gọi mỗi giờ; bị từ chối thì giữ bản xem trước trước đó.
 */
object WidgetPreviews {
    private val handler by lazy { Handler(HandlerThread("widget-previews").apply { start() }.looper) }

    /** App thường gọi cập nhật vài lần liền nhau: gộp lại thành một lần sau 3 giây để không phí lượt bị giới hạn */
    fun schedule(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM) return
        val appContext = context.applicationContext
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ publish(appContext) }, 3_000)
    }

    private fun publish(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM) return
        val manager = AppWidgetManager.getInstance(context)
        val loggedIn = ThreeDaysScheduleWidgetProvider.readSnapshotJson(context) != null
        val id = AppWidgetManager.INVALID_APPWIDGET_ID
        val renderers: List<Pair<Class<*>, ((RemoteViews) -> Unit) -> Unit>> = listOf(
            SingleDay2x2ScheduleWidgetProvider::class.java to { sink -> SingleDay2x2ScheduleWidgetProvider.updateAppWidget(context, manager, id, sink) },
            MonthToday4x2ScheduleWidgetProvider::class.java to { sink -> MonthToday4x2ScheduleWidgetProvider.updateAppWidget(context, manager, id, sink) },
            ThreeDaysScheduleWidgetProvider::class.java to { sink -> ThreeDaysScheduleWidgetProvider.updateAppWidget(context, manager, id, sink) },
            WeeklyScheduleWidgetProvider::class.java to { sink -> WeeklyScheduleWidgetProvider.updateAppWidget(context, manager, id, sink) }
        )
        for ((cls, render) in renderers) {
            val provider = ComponentName(context, cls)
            try {
                if (!loggedIn) {
                    manager.removeWidgetPreview(provider, AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN)
                } else {
                    render { views ->
                        if (!manager.setWidgetPreview(provider, AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN, views)) {
                            android.util.Log.i("WidgetPreviews", "${cls.simpleName}: bị giới hạn tần suất, giữ bản xem trước cũ")
                        }
                    }
                }
            } catch (e: Exception) {
                android.util.Log.w("WidgetPreviews", "${cls.simpleName}: ${e.message}")
            }
        }
    }
}
