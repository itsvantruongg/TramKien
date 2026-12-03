package com.tramkien.hau

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.app.UiModeManager
import android.content.res.Configuration
import android.content.res.Resources
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: BƯỚC 2 - WIDGET HÔM NAY (2x2)
 *
 * Yêu cầu:
 * 1. Đọc bản chụp lịch từ file JSON widget_schedule_snapshot.json trong context.filesDir
 * 2. Không đọc trực tiếp SQLite, không hardcode bảng giờ tiết hay regex ngày.
 * 3. So sánh startMs, endMs với now để tính trạng thái current, upcoming, past.
 * 4. Thứ tự ưu tiên 5 cấp chuẩn Mục 3.1 & 3.6.
 * 5. Thanh tiến độ 4dp (ẩn nếu endEstimated == true).
 * 6. Dòng giờ "Đến HH:mm" khi đang học/thi, "Lúc HH:mm" khi sắp tới (kèm phòng).
 * 7. AlarmManager.setAndAllowWhileIdle cập nhật đúng mốc giờ tiếp theo.
 * 8. Deep link tramkien://schedule?date=yyyy-MM-dd&sessionId=...
 * 9. Tuyệt đối không vi phạm AC-08 (không hardcode mốc giờ dạng \\b\\d{1,2}:\\d{2}\\b).
 */
typealias TodayWidgetProvider = SingleDay2x2ScheduleWidgetProvider

class SingleDay2x2ScheduleWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateAppWidget(context, appWidgetManager, appWidgetId)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action
        if (action == AppWidgetManager.ACTION_APPWIDGET_UPDATE ||
            action == ACTION_UPDATE_WIDGET ||
            action == Intent.ACTION_TIME_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_DATE_CHANGED ||
            action == Intent.ACTION_BOOT_COMPLETED
        ) {
            val appWidgetManager = AppWidgetManager.getInstance(context)
            val thisWidget = ComponentName(context, SingleDay2x2ScheduleWidgetProvider::class.java)
            val appWidgetIds = appWidgetManager.getAppWidgetIds(thisWidget)
            for (appWidgetId in appWidgetIds) {
                updateAppWidget(context, appWidgetManager, appWidgetId)
            }
        }
    }

    companion object {
        const val ACTION_UPDATE_WIDGET = "com.tramkien.hau.ACTION_UPDATE_WIDGET"
        private const val SNAPSHOT_FILE_NAME = "widget_schedule_snapshot.json"
        private const val VN_TIMEZONE_ID = "Asia/Ho_Chi_Minh"
        private const val ALARM_REQUEST_CODE = 202
        /** Đang học/thi: vẽ lại thanh tiến độ mỗi 5 phút */
        private const val PROGRESS_TICK_MS = 5L * 60 * 1000

        data class SessionData(
            val id: Int,
            val kind: String, // "class" hoặc "exam"
            val subject: String,
            val shortName: String,
            /** Tên viết tắt toàn bộ ("HĐH") cho dòng ca sau */
            val abbr: String,
            val startMs: Long,
            val endMs: Long,
            val room: String,
            val teacher: String?,
            val seat: String?,
            val color: Int,
            val endEstimated: Boolean
        )

        fun isSystemDarkMode(context: Context): Boolean {
            val uiModeManager = context.getSystemService(Context.UI_MODE_SERVICE) as? UiModeManager
            if (uiModeManager != null) {
                if (uiModeManager.nightMode == UiModeManager.MODE_NIGHT_YES) return true
                if (uiModeManager.nightMode == UiModeManager.MODE_NIGHT_NO) return false
            }
            val systemNight = (Resources.getSystem().configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            if (systemNight) return true

            return (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        }

        fun getThemedContext(context: Context): Context {
            val isDark = isSystemDarkMode(context)
            val config = Configuration(context.resources.configuration)
            config.uiMode = (config.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
                (if (isDark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO)
            return context.createConfigurationContext(config)
        }

        fun setViewTextColorRes(views: RemoteViews, viewId: Int, colorResId: Int, context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColor(viewId, "setTextColor", colorResId)
            } else {
                val themedContext = getThemedContext(context)
                @Suppress("DEPRECATION")
                val color = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    themedContext.getColor(colorResId)
                } else {
                    themedContext.resources.getColor(colorResId)
                }
                views.setTextColor(viewId, color)
            }
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            /** Khác null: chỉ dựng giao diện để làm bản xem trước (WidgetPreviews), không cập nhật widget/hẹn giờ */
            preview: ((RemoteViews) -> Unit)? = null
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_schedule_single_day_2x2)
            val nowMs = System.currentTimeMillis()
            val vnTz = TimeZone.getTimeZone(VN_TIMEZONE_ID)
            val timeFormat = SimpleDateFormat("HH:mm", Locale.getDefault()).apply { timeZone = vnTz }
            val dateFormatIso = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).apply { timeZone = vnTz }

            val isDark = isSystemDarkMode(context)

            // Màu Token chuẩn Mục 1.4 & 1.5
            val textPrimary = if (isDark) Color.parseColor("#FFFFFF") else Color.parseColor("#1F1F1E")
            val textSecondary = if (isDark) Color.parseColor("#D3D1C7") else Color.parseColor("#5F5E5A")
            val textDimmed = if (isDark) Color.parseColor("#A8A69E") else Color.parseColor("#888780")

            val snapshotObj = readSnapshotJson(context)
            if (snapshotObj == null || snapshotObj.optInt("version", 0) != 1) {
                // Trạng thái 0: Chưa có bản chụp / chưa đăng nhập
                renderEmptyState(
                    views = views,
                    title = "Đăng nhập để xem lịch",
                    subtitle = "",
                    textPrimary = textPrimary,
                    textSecondary = textSecondary,
                    deepLinkUri = "tramkien://schedule?date=${dateFormatIso.format(Date(nowMs))}"
                )
                setOnClickPendingIntent(context, views, "tramkien://schedule?date=${dateFormatIso.format(Date(nowMs))}", appWidgetId)
                if (preview != null) preview(views) else appWidgetManager.updateAppWidget(appWidgetId, views)
                return
            }

            val sessions = parseSessions(snapshotObj)
            val calNow = Calendar.getInstance(vnTz).apply { timeInMillis = nowMs }
            val calTomorrow = (calNow.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, 1) }
            val ddmm = SimpleDateFormat("dd/MM", Locale.getDefault()).apply { timeZone = vnTz }
            // "Hôm nay" / "Ngày mai" / "T2 07/12"
            fun dayLabel(ms: Long): String = when {
                isSameDay(ms, calNow, vnTz) -> "Hôm nay"
                isSameDay(ms, calTomorrow, vnTz) -> "Ngày mai"
                else -> "${formatWeekdayAbbr(ms, vnTz)} ${ddmm.format(Date(ms))}"
            }
            val examFirst = compareBy<SessionData>({ it.startMs }, { if (it.kind == "exam") 0 else 1 })
            val deadlineMs = nowMs + 7L * 24 * 60 * 60 * 1000

            // Khối chính: môn đang học/thi (ưu tiên thi), nếu không thì môn sắp tới gần nhất trong 7 ngày
            val active = sessions.filter { it.startMs <= nowMs && nowMs < it.endMs }
                .sortedWith(compareBy({ if (it.kind == "exam") 0 else 1 }, { it.startMs }))
                .firstOrNull()
            val main = active ?: sessions.filter { it.startMs > nowMs && it.startMs <= deadlineMs }
                .sortedWith(examFirst).firstOrNull()

            if (main != null) {
                val isExam = main.kind == "exam"
                val isCurrent = main === active
                val event = when {
                    isCurrent && isExam -> "Đang thi"
                    isCurrent -> "Đang học"
                    isExam -> "Sắp thi"
                    else -> "Sắp học"
                }
                views.setViewVisibility(R.id.widget_empty_container, View.GONE)
                views.setViewVisibility(R.id.widget_session_content, View.VISIBLE)
                // Nhãn: "Hôm nay · " chữ phụ, trạng thái xanh khi học / đỏ khi thi
                val eventId = if (isExam) R.id.widget_status_label_exam else R.id.widget_status_label_accent
                val otherEventId = if (isExam) R.id.widget_status_label_accent else R.id.widget_status_label_exam
                views.setViewVisibility(R.id.widget_status_label, View.VISIBLE)
                views.setTextViewText(R.id.widget_status_label, "${dayLabel(main.startMs)} · ")
                views.setViewVisibility(eventId, View.VISIBLE)
                views.setTextViewText(eventId, event)
                views.setViewVisibility(otherEventId, View.GONE)

                // Tên môn đầy đủ, tối đa 2 hàng
                views.setTextViewText(R.id.widget_subject_name, truncatePreserveSuffix(main.subject, 40))

                // Thanh tiến độ khi đang học/thi (ẩn nếu không rõ giờ kết thúc)
                val showProgress = isCurrent && !main.endEstimated
                val progressPercent = if (showProgress && main.endMs > main.startMs) {
                    (((nowMs - main.startMs).toFloat() / (main.endMs - main.startMs)) * 100).toInt().coerceIn(0, 100)
                } else 0
                val barId = if (isExam) R.id.widget_progress_bar_exam else R.id.widget_progress_bar
                for (id in intArrayOf(R.id.widget_progress_bar, R.id.widget_progress_bar_exam)) {
                    views.setViewVisibility(id, if (showProgress && id == barId) View.VISIBLE else View.GONE)
                }
                if (showProgress) views.setProgressBar(barId, 100, progressPercent, false)

                // Dòng giờ: "Đến 09:20 · phòng" / "Lúc 14:40 · phòng"
                val timeText = when {
                    isCurrent && main.endEstimated -> "Từ ${timeFormat.format(Date(main.startMs))}"
                    isCurrent -> "Đến ${timeFormat.format(Date(main.endMs))}"
                    else -> "Lúc ${timeFormat.format(Date(main.startMs))}"
                }
                val parts = mutableListOf(timeText)
                if (main.room.trim().isNotEmpty()) parts.add(main.room.trim())
                views.setTextViewText(R.id.widget_sub_info, parts.joinToString(" · "))

                val dateIso = dateFormatIso.format(Date(main.startMs))
                setOnClickPendingIntent(context, views, "tramkien://schedule?date=$dateIso&sessionId=${main.id}", appWidgetId)

                // Ca sau: môn bắt đầu sau khi môn chính kết thúc, trong 7 ngày tới.
                // Cùng ngày với môn chính mà còn ca thi thì ưu tiên hiện ca thi ("Tiếp theo · 14:40" + badge THI).
                val mainCal = Calendar.getInstance(vnTz).apply { timeInMillis = main.startMs }
                val after = sessions.filter { it.id != main.id && it.startMs >= main.endMs && it.startMs <= deadlineMs }
                    .sortedWith(examFirst)
                val sameDayExam = after.firstOrNull { it.kind == "exam" && isSameDay(it.startMs, mainCal, vnTz) }
                val next = sameDayExam ?: after.firstOrNull()
                if (next != null) {
                    views.setViewVisibility(R.id.widget_next_container, View.VISIBLE)
                    val nextDay = if (isSameDay(next.startMs, mainCal, vnTz)) "Tiếp theo" else dayLabel(next.startMs)
                    views.setTextViewText(R.id.widget_next_label, "$nextDay · ${timeFormat.format(Date(next.startMs))}")
                    setViewTextColorRes(views, R.id.widget_next_label, R.color.widget_text_secondary, context)
                    // [THI] tên viết tắt …… phòng
                    val nextIsExam = next.kind == "exam"
                    WidgetPalette(isDark).bindExamTag(views, R.id.widget_next_tag, nextIsExam)
                    val abbr = next.abbr.trim().ifEmpty { next.shortName.trim() }.ifEmpty { next.subject.trim() }
                    views.setTextViewText(R.id.widget_next_title, abbr)
                    setViewTextColorRes(views, R.id.widget_next_title,
                        if (nextIsExam) R.color.widget_exam_text else R.color.widget_text_primary, context)
                    val nextRoom = WeeklyScheduleWidgetProvider.simplifyRoom(next.room)
                    views.setTextViewText(R.id.widget_next_room, nextRoom)
                    views.setViewVisibility(R.id.widget_next_room, if (nextRoom.isEmpty()) View.GONE else View.VISIBLE)
                } else {
                    views.setViewVisibility(R.id.widget_next_container, View.GONE)
                }
            } else {
                // Không có lịch 7 ngày tới
                val todayIso = dateFormatIso.format(Date(nowMs))
                val deepLink = "tramkien://schedule?date=$todayIso"
                renderEmptyState(
                    views = views,
                    title = "Không có lịch 7 ngày tới",
                    subtitle = "",
                    textPrimary = textPrimary,
                    textSecondary = textSecondary,
                    deepLinkUri = deepLink
                )
                views.setViewVisibility(R.id.widget_status_label, View.VISIBLE)
                views.setTextViewText(R.id.widget_status_label, "Hôm nay")
                setOnClickPendingIntent(context, views, deepLink, appWidgetId)
            }

            if (preview != null) { preview(views); return }
            appWidgetManager.updateAppWidget(appWidgetId, views)

            // Vẽ lại ở mốc bắt đầu/kết thúc môn, nửa đêm, và mỗi 5 phút khi đang học để thanh tiến độ chạy
            scheduleNextAlarm(context, sessions, nowMs, vnTz, inProgress = main != null && main === active && !main.endEstimated)
        }

        private fun renderEmptyState(
            views: RemoteViews,
            title: String,
            subtitle: String,
            textPrimary: Int,
            textSecondary: Int,
            deepLinkUri: String
        ) {
            views.setViewVisibility(R.id.widget_status_label, View.GONE)
            views.setViewVisibility(R.id.widget_status_label_accent, View.GONE)
            views.setViewVisibility(R.id.widget_status_label_exam, View.GONE)
            views.setViewVisibility(R.id.widget_session_content, View.GONE)
            views.setViewVisibility(R.id.widget_progress_bar, View.GONE)
            views.setViewVisibility(R.id.widget_progress_bar_exam, View.GONE)
            views.setViewVisibility(R.id.widget_next_container, View.GONE)

            views.setViewVisibility(R.id.widget_empty_container, View.VISIBLE)
            views.setTextViewText(R.id.widget_empty_title, title)

            if (subtitle.isNotEmpty()) {
                views.setViewVisibility(R.id.widget_empty_subtitle, View.VISIBLE)
                views.setTextViewText(R.id.widget_empty_subtitle, subtitle)
            } else {
                views.setViewVisibility(R.id.widget_empty_subtitle, View.GONE)
            }
        }

        private fun setOnClickPendingIntent(
            context: Context,
            views: RemoteViews,
            deepLinkUri: String,
            appWidgetId: Int
        ) {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(deepLinkUri)).apply {
                setClass(context, MainActivity::class.java)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)
        }

        private fun scheduleNextAlarm(
            context: Context,
            sessions: List<SessionData>,
            nowMs: Long,
            vnTz: TimeZone,
            inProgress: Boolean
        ) {
            val candidateMs = mutableListOf<Long>()
            if (inProgress) candidateMs.add(nowMs + PROGRESS_TICK_MS)
            for (s in sessions) {
                if (s.startMs > nowMs) candidateMs.add(s.startMs)
                if (s.endMs > nowMs) candidateMs.add(s.endMs)
            }

            // Mốc nửa đêm chuyển sang ngày mới tại Việt Nam
            val cal = Calendar.getInstance(vnTz).apply {
                timeInMillis = nowMs
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            candidateMs.add(cal.timeInMillis)

            val nextMs = candidateMs.filter { it > nowMs }.minOrNull() ?: return
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, SingleDay2x2ScheduleWidgetProvider::class.java).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
            }
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                ALARM_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, nextMs, pendingIntent)
                } else {
                    alarmManager.set(AlarmManager.RTC_WAKEUP, nextMs, pendingIntent)
                }
            } catch (e: Exception) {
                android.util.Log.e("SingleDay2x2", "Cannot set alarm", e)
            }
        }

        private fun readSnapshotJson(context: Context): JSONObject? {
            return try {
                val file = File(context.filesDir, SNAPSHOT_FILE_NAME)
                val jsonStr = if (!file.exists()) {
                    val noBackupFile = File(context.noBackupFilesDir, SNAPSHOT_FILE_NAME)
                    if (noBackupFile.exists()) noBackupFile.readText() else null
                } else {
                    file.readText()
                } ?: return null
                val obj = JSONObject(jsonStr)
                if (obj.optInt("version", 0) != 1) return null
                if (!WidgetIds.ownerMatches(context, obj)) return null
                val genAt = obj.optLong("generatedAt", 0L)
                val maxAgeMs = 180L * 24 * 60 * 60 * 1000
                if (genAt > 0 && (System.currentTimeMillis() - genAt > maxAgeMs)) return null
                obj
            } catch (e: Exception) {
                null
            }
        }

        private fun parseSessions(snapshotObj: JSONObject): List<SessionData> {
            val list = mutableListOf<SessionData>()
            val arr = snapshotObj.optJSONArray("sessions") ?: return list
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                val id = item.optInt("id", 0)
                val kind = item.optString("kind", "class")
                val subject = item.optString("subject", "")
                val shortName = item.optString("short", "")
                val abbr = item.optString("abbr", "")
                val startMs = item.optLong("startMs", 0L)
                val endMs = item.optLong("endMs", 0L)
                val room = item.optString("room", "")
                val teacher = if (item.has("teacher") && !item.isNull("teacher")) item.optString("teacher") else null
                val seat = if (item.has("seat") && !item.isNull("seat")) item.optString("seat") else null
                val color = item.optInt("color", 0)
                val endEstimated = item.optBoolean("endEstimated", false)

                list.add(
                    SessionData(
                        id = id,
                        kind = kind,
                        subject = subject,
                        shortName = shortName,
                        abbr = abbr,
                        startMs = startMs,
                        endMs = endMs,
                        room = room,
                        teacher = teacher,
                        seat = seat,
                        color = color,
                        endEstimated = endEstimated
                    )
                )
            }
            return list
        }

        private fun isSameDay(epochMs: Long, calTarget: Calendar, vnTz: TimeZone): Boolean {
            val cal = Calendar.getInstance(vnTz).apply { timeInMillis = epochMs }
            return cal.get(Calendar.YEAR) == calTarget.get(Calendar.YEAR) &&
                    cal.get(Calendar.DAY_OF_YEAR) == calTarget.get(Calendar.DAY_OF_YEAR)
        }

        private fun formatWeekdayAbbr(epochMs: Long, vnTz: TimeZone): String {
            val cal = Calendar.getInstance(vnTz).apply { timeInMillis = epochMs }
            return when (cal.get(Calendar.DAY_OF_WEEK)) {
                Calendar.MONDAY -> "T2"
                Calendar.TUESDAY -> "T3"
                Calendar.WEDNESDAY -> "T4"
                Calendar.THURSDAY -> "T5"
                Calendar.FRIDAY -> "T6"
                Calendar.SATURDAY -> "T7"
                Calendar.SUNDAY -> "CN"
                else -> "CN"
            }
        }

        /**
         * Quy tắc cắt tên dài bảo tồn hậu tố (Ellipsis Preservation - AC-09)
         */
        fun truncatePreserveSuffix(name: String, maxLength: Int): String {
            val trimmed = name.trim()
            if (trimmed.length <= maxLength) return trimmed

            val regex = Regex("(\\s+(?:[0-9]+|[IVXLCDM]+|[A-Za-z]))$")
            val match = regex.find(trimmed)
            if (match != null) {
                val suffix = match.value
                val budget = maxLength - 1 - suffix.length
                if (budget >= 6) {
                    val leftBudget = (budget * 0.55).toInt()
                    val rightBudget = budget - leftBudget
                    val leftPart = trimmed.substring(0, leftBudget).trimEnd()
                    val beforeSuffix = trimmed.substring(0, match.range.first)
                    val rightStart = beforeSuffix.length - rightBudget
                    val rightPart = if (rightStart > leftBudget) {
                        beforeSuffix.substring(rightStart).trimStart()
                    } else ""
                    return if (rightPart.isNotEmpty()) {
                        "$leftPart…$rightPart$suffix"
                    } else {
                        "$leftPart…$suffix"
                    }
                }
            }
            return "${trimmed.substring(0, (maxLength - 1).coerceAtLeast(1)).trimEnd()}…"
        }
    }
}
