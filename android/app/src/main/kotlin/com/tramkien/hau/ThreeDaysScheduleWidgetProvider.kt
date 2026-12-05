package com.tramkien.hau

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.UiModeManager
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.content.res.Resources
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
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
 * SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: BƯỚC 4 - WIDGET 3 NGÀY (4x2)
 *
 * Yêu cầu:
 * 1. Đọc bản chụp lịch JSON widget_schedule_snapshot.json từ vùng chia sẻ file.
 * 2. Chia 3 cột bằng nhau (khoảng cách 8dp): Hôm nay, Ngày mai, Ngày kia.
 * 3. Tiêu đề cột (cỡ 11, vừa): Cột hôm nay "Hôm nay dd", hai ngày còn lại "Thứ · dd".
 * 4. Kỷ luật ẩn hiện "+N": Chỉ hiện khi N > 0, ẩn hoàn toàn khi N = 0 (bỏ +0).
 * 5. Mỗi cột tối đa 2 thẻ môn: Dòng 1 "HH:mm · phòng" (vừa), Dòng 2 shortName. Phòng viết gọn.
 * 6. Cột hôm nay bỏ qua môn đã kết thúc (past). Môn đang học có viền accent.
 * 7. QUY TẮC ƯU TIÊN LỊCH THI (AC-11): Lịch thi mang nền đỏ và LUÔN LUÔN ĐƯỢC ƯU TIÊN vào 1 trong 2 thẻ.
 * 8. Cột trống: Hiển thị chữ "Trống".
 * 9. Không vi phạm AC-08 (không hardcode mốc giờ dạng \b\d{1,2}:\d{2}\b).
 */
typealias ThreeDayWidgetProvider = ThreeDaysScheduleWidgetProvider

class ThreeDaysScheduleWidgetProvider : AppWidgetProvider() {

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
        val appWidgetManager = AppWidgetManager.getInstance(context)
        val thisWidget = ComponentName(context, ThreeDaysScheduleWidgetProvider::class.java)

        when (action) {
            AppWidgetManager.ACTION_APPWIDGET_UPDATE,
            ACTION_UPDATE_WIDGET,
            ACTION_UPDATE_WIDGET_THREE_DAYS,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED -> {
                val appWidgetIds = appWidgetManager.getAppWidgetIds(thisWidget)
                for (id in appWidgetIds) {
                    updateAppWidget(context, appWidgetManager, id)
                }
            }
        }
    }

    companion object {
        const val ACTION_UPDATE_WIDGET = "com.tramkien.hau.ACTION_UPDATE_WIDGET"
        const val ACTION_UPDATE_WIDGET_THREE_DAYS = "com.tramkien.hau.ACTION_UPDATE_WIDGET_THREE_DAYS"

        private const val SNAPSHOT_FILE_NAME = "widget_schedule_snapshot.json"
        private const val VN_TIMEZONE_ID = "Asia/Ho_Chi_Minh"
        private const val ALARM_REQUEST_CODE = 403

        data class SessionData(
            val id: Int,
            val kind: String, // "class" hoặc "exam"
            val subject: String,
            val shortName: String,
            val startMs: Long,
            val endMs: Long,
            val room: String,
            val teacher: String?,
            val seat: String?,
            val color: Int,
            val endEstimated: Boolean,
            /** Tên viết tắt toàn bộ (Dart sinh), dùng khi ngày có > 2 môn */
            val abbr: String = ""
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
            val isDark = isSystemDarkMode(context)
            val views = RemoteViews(context.packageName, R.layout.widget_schedule_three_days)

            val vnTz = TimeZone.getTimeZone(VN_TIMEZONE_ID)
            val nowMs = System.currentTimeMillis()

            val timeFormat = SimpleDateFormat("HH:mm", Locale.US).apply {
                timeZone = vnTz
            }

            val snapshotObj = readSnapshotJson(context)
            val allSessions = parseSessions(snapshotObj)

            // Deep link chung
            val rootIntent = Intent(Intent.ACTION_VIEW, Uri.parse("tramkien://schedule")).apply {
                setClass(context, MainActivity::class.java)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val rootPending = PendingIntent.getActivity(
                context,
                appWidgetId,
                rootIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, rootPending)

            if (snapshotObj == null || snapshotObj.optInt("version", 0) != 1) {
                // Trạng thái 0: Chưa có bản chụp -> Hiển thị "Đăng nhập để xem lịch"
                views.setViewVisibility(R.id.empty_state_container, View.VISIBLE)
                views.setViewVisibility(R.id.content_container, View.GONE)
            } else {
                views.setViewVisibility(R.id.empty_state_container, View.GONE)
                views.setViewVisibility(R.id.content_container, View.VISIBLE)

                // Dòng thời gian, đồng bộ iOS: tối đa 3 môn/cột, ưu tiên ca thi,
                // "+N môn · đến 19h15" khi bị ẩn, hôm nay không có nhãn số môn.
                val palette = WidgetPalette(isDark)
                // Tỷ lệ theo bề ngang widget (mốc 338dp), giới hạn 0.9 – 1.1
                val k = widthScale(appWidgetManager, appWidgetId)
                applyScale(context, views, k)
                val colContainers = intArrayOf(R.id.col_1_container, R.id.col_2_container, R.id.col_3_container)
                val colTitles = intArrayOf(R.id.col_1_title, R.id.col_2_title, R.id.col_3_title)
                val colBadges = intArrayOf(R.id.col_1_badge, R.id.col_2_badge, R.id.col_3_badge)
                val colEmpties = intArrayOf(R.id.col_1_empty, R.id.col_2_empty, R.id.col_3_empty)
                val colCardsList = intArrayOf(R.id.col_1_cards, R.id.col_2_cards, R.id.col_3_cards)
                val colFooters = intArrayOf(R.id.col_1_footer, R.id.col_2_footer, R.id.col_3_footer)
                val maxRows = 3
                val dayMs = 86_400_000L
                val todayStartMs = Calendar.getInstance(vnTz).apply {
                    timeInMillis = nowMs
                    set(Calendar.HOUR_OF_DAY, 0)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
                val sorted = allSessions.sortedBy { it.startMs }

                val scale = k
                for (colIdx in 0..2) {
                    val c = colIdx + 1
                    val dayStartMs = todayStartMs + colIdx * dayMs
                    val isTodayCol = colIdx == 0
                    val calDay = Calendar.getInstance(vnTz).apply { timeInMillis = dayStartMs }
                    val ddMm = String.format(
                        Locale.US, "%02d/%02d",
                        calDay.get(Calendar.DAY_OF_MONTH), calDay.get(Calendar.MONTH) + 1
                    )
                    val title = if (isTodayCol) "Hôm nay $ddMm" else "${getVietnameseWeekdayAbbr(dayStartMs)} · $ddMm"
                    views.setTextViewText(colTitles[colIdx], title)
                    palette.text(views, colTitles[colIdx]) { p -> if (isTodayCol) p.acc else p.t1 }

                    val dateIsoStr = String.format(
                        Locale.US, "%04d-%02d-%02d",
                        calDay.get(Calendar.YEAR), calDay.get(Calendar.MONTH) + 1, calDay.get(Calendar.DAY_OF_MONTH)
                    )
                    val colIntent = Intent(Intent.ACTION_VIEW, Uri.parse("tramkien://schedule?date=$dateIsoStr")).apply {
                        setClass(context, MainActivity::class.java)
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    }
                    val colPending = PendingIntent.getActivity(
                        context,
                        (appWidgetId * 10) + colIdx,
                        colIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    views.setOnClickPendingIntent(colContainers[colIdx], colPending)
                    views.setOnClickPendingIntent(colTitles[colIdx], colPending)
                    views.setOnClickPendingIntent(colEmpties[colIdx], colPending)

                    val daySessions = sorted.filter { it.startMs >= dayStartMs && it.startMs < dayStartMs + dayMs }
                    val subjectCount = daySessions.map { it.subject.trim() }.toSet().size

                    if (!isTodayCol && daySessions.isNotEmpty()) {
                        views.setTextViewText(colBadges[colIdx], "$subjectCount môn")
                        palette.text(views, colBadges[colIdx]) { p -> p.t2 }
                        views.setViewVisibility(colBadges[colIdx], View.VISIBLE)
                    } else {
                        views.setViewVisibility(colBadges[colIdx], View.GONE)
                    }

                    if (daySessions.isEmpty()) {
                        views.setViewVisibility(context.resources.getIdentifier("col_${c}_past", "id", context.packageName), View.GONE)
                        views.setTextViewText(colEmpties[colIdx], "Không có lịch")
                        palette.text(views, colEmpties[colIdx]) { p -> p.t3 }
                        views.setViewVisibility(colEmpties[colIdx], View.VISIBLE)
                        views.setViewVisibility(colCardsList[colIdx], View.GONE)
                        continue
                    }
                    views.setViewVisibility(colEmpties[colIdx], View.GONE)
                    views.setViewVisibility(colCardsList[colIdx], View.VISIBLE)

                    val pool = if (isTodayCol) daySessions.filter { it.endMs > nowMs } else daySessions
                    val finishedToday = isTodayCol && pool.isEmpty()
                    // Hôm nay còn môn chưa học: "✓ N môn đã xong" (xanh lá) ngay dưới tiêu đề
                    val pastId = context.resources.getIdentifier("col_${c}_past", "id", context.packageName)
                    val donePast = daySessions.filter { it.endMs <= nowMs }
                    if (isTodayCol && !finishedToday && donePast.isNotEmpty()) {
                        views.setTextViewText(pastId, "✓ ${donePast.map { it.subject.trim() }.toSet().size} môn đã xong")
                        palette.text(views, pastId) { p -> p.ok }
                        views.setViewVisibility(pastId, View.VISIBLE)
                    } else {
                        views.setViewVisibility(pastId, View.GONE)
                    }
                    val visible = if (finishedToday) {
                        daySessions.takeLast(maxRows)
                    } else {
                        WidgetPalette.pickVisible(pool, maxRows, { it.kind == "exam" }, { it.startMs })
                    }
                    // Cột chỉ hiện ≤ 2 thẻ (kể cả hôm nay đã học xong bớt): tên đầy đủ tối đa 2 dòng; > 2 thẻ: viết tắt toàn bộ
                    val compact = visible.size > 2

                    for (k in 1..maxRows) {
                        val rowId = context.resources.getIdentifier("col_${c}_card_${k}", "id", context.packageName)
                        val session = visible.getOrNull(k - 1)
                        if (session == null) {
                            views.setViewVisibility(rowId, View.GONE)
                            continue
                        }
                        bindTimelineRow(
                            context, views, c, k, session, nowMs, timeFormat, palette,
                            compact = compact,
                            isFirst = k == 1,
                            isLast = k == visible.size,
                            appWidgetId = appWidgetId,
                            scale = scale
                        )
                        views.setViewVisibility(rowId, View.VISIBLE)
                    }

                    val footer = if (finishedToday) {
                        "✓ Đã xong $subjectCount môn"
                    } else {
                        WidgetPalette.moreLabel(pool.size - visible.size, pool.last().endMs, timeFormat)
                    }
                    if (footer != null) {
                        views.setTextViewText(colFooters[colIdx], footer)
                        palette.text(views, colFooters[colIdx]) { p -> if (finishedToday) p.ok else p.t2 }
                        views.setViewVisibility(colFooters[colIdx], View.VISIBLE)
                    } else {
                        views.setViewVisibility(colFooters[colIdx], View.GONE)
                    }
                }
            }

            if (preview != null) { preview(views); return }
            appWidgetManager.updateAppWidget(appWidgetId, views)
            scheduleNextAlarm(context, allSessions)
        }

        /** Hệ số tỷ lệ theo bề ngang thật của widget so với mốc 338dp, giới hạn 0.9 – 1.1 */
        private fun widthScale(appWidgetManager: AppWidgetManager, appWidgetId: Int): Float {
            val w = appWidgetManager.getAppWidgetOptions(appWidgetId)
                ?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
            return if (w <= 0) 1f else (w / 338f).coerceIn(0.9f, 1.1f)
        }

        /** Cỡ chữ tiêu đề cột, lề và khoảng cách giữa cột nhân theo hệ số [k] */
        private fun applyScale(context: Context, views: RemoteViews, k: Float) {
            fun px(dp: Float) = (dp * context.resources.displayMetrics.density).toInt()
            views.setViewPadding(R.id.widget_root, px(8f * k), px(10f * k), px(8f * k), px(10f * k))
            for (c in 1..3) {
                fun id(name: String) = context.resources.getIdentifier("col_${c}_$name", "id", context.packageName)
                views.setTextViewTextSize(id("title"), TypedValue.COMPLEX_UNIT_SP, 11f * k)
                views.setTextViewTextSize(id("badge"), TypedValue.COMPLEX_UNIT_SP, 9.5f * k)
                views.setTextViewTextSize(id("empty"), TypedValue.COMPLEX_UNIT_SP, 10.5f * k)
                views.setTextViewTextSize(id("footer"), TypedValue.COMPLEX_UNIT_SP, 9.5f * k)
                views.setTextViewTextSize(id("past"), TypedValue.COMPLEX_UNIT_SP, 10f * k)
                if (c > 1 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    views.setViewLayoutMargin(id("container"), RemoteViews.MARGIN_LEFT, 8f * k, TypedValue.COMPLEX_UNIT_DIP)
                }
            }
        }

        private fun bindTimelineRow(
            context: Context,
            views: RemoteViews,
            col: Int,
            row: Int,
            session: SessionData,
            nowMs: Long,
            timeFormat: SimpleDateFormat,
            palette: WidgetPalette,
            compact: Boolean,
            isFirst: Boolean,
            isLast: Boolean,
            appWidgetId: Int,
            scale: Float
        ) {
            fun id(suffix: String) = context.resources.getIdentifier("col_${col}_card_${row}$suffix", "id", context.packageName)
            views.setTextViewTextSize(id("_time_room"), TypedValue.COMPLEX_UNIT_SP, 11f * scale)
            views.setTextViewTextSize(id("_room"), TypedValue.COMPLEX_UNIT_SP, 11f * scale)
            views.setTextViewTextSize(id("_title"), TypedValue.COMPLEX_UNIT_SP, 11f * scale)
            views.setTextViewTextSize(id("_tag"), TypedValue.COMPLEX_UNIT_SP, 8.5f * scale)
            val isExam = session.kind == "exam"
            val state = WidgetPalette.rowState(session.startMs, session.endMs, nowMs)

            // Điểm đánh dấu: rỗng viền màu môn (sắp tới), đặc màu nhấn (đang học), xám (đã qua)
            val markerId = id("_marker")
            when (state) {
                WidgetPalette.RowState.NEXT -> {
                    views.setImageViewResource(markerId, R.drawable.widget_tl_ring)
                    palette.color(views, markerId, "setColorFilter") { p -> if (isExam) p.exam else p.subject(session.color) }
                }
                WidgetPalette.RowState.NOW -> {
                    views.setImageViewResource(markerId, R.drawable.widget_tl_dot)
                    palette.color(views, markerId, "setColorFilter") { p -> p.acc }
                }
                WidgetPalette.RowState.PAST -> {
                    views.setImageViewResource(markerId, R.drawable.widget_tl_dot)
                    palette.color(views, markerId, "setColorFilter") { p -> p.line }
                }
            }
            // Đường nối dọc chỉ nằm giữa các điểm
            palette.color(views, id("_line_top"), "setBackgroundColor") { p -> p.line }
            palette.color(views, id("_line_bottom"), "setBackgroundColor") { p -> p.line }
            views.setViewVisibility(id("_line_top"), if (isFirst) View.GONE else View.VISIBLE)
            views.setViewVisibility(id("_line_bottom"), if (isLast) View.GONE else View.VISIBLE)

            val startStr = timeFormat.format(Date(session.startMs))
            // Giờ góc trái, phòng góc phải
            views.setTextViewText(id("_time_room"), palette.boldTime(startStr))
            palette.text(views, id("_time_room")) { p ->
                when (state) {
                    WidgetPalette.RowState.NOW -> p.acc
                    WidgetPalette.RowState.PAST -> p.t3
                    WidgetPalette.RowState.NEXT -> p.t1
                }
            }
            val room = simplifyRoom(session.room)
            views.setTextViewText(id("_room"), room)
            palette.text(views, id("_room")) { p -> if (state == WidgetPalette.RowState.PAST) p.t3 else p.t2 }
            views.setViewVisibility(id("_room"), if (room.isEmpty()) View.GONE else View.VISIBLE)

            val name = if (compact) {
                session.abbr.trim().ifEmpty {
                    if (session.shortName.trim().isNotEmpty()) session.shortName.trim() else session.subject.trim()
                }
            } else {
                truncatePreserveSuffix(session.subject.trim().ifEmpty { session.shortName.trim() }, 48)
            }
            val titleId = id("_title")
            // Ca thi: nhãn THI đè góc trái, dòng đầu của tên thụt vào chừa chỗ, dòng 2 dùng hết bề ngang cột
            views.setTextViewText(titleId, palette.nameAfterTag(context, name, isExam, 8.5f * scale, 3f))
            palette.text(views, titleId) { p -> if (state == WidgetPalette.RowState.PAST) p.t3 else p.t1 }
            palette.bindExamTag(views, id("_tag"), isExam)
            views.setInt(titleId, "setMaxLines", if (compact) 1 else 2)

            val sessionCal = Calendar.getInstance(TimeZone.getTimeZone(VN_TIMEZONE_ID)).apply {
                timeInMillis = session.startMs
            }
            val dateIsoStr = String.format(
                Locale.US,
                "%04d-%02d-%02d",
                sessionCal.get(Calendar.YEAR),
                sessionCal.get(Calendar.MONTH) + 1,
                sessionCal.get(Calendar.DAY_OF_MONTH)
            )
            val cardIntent = Intent(Intent.ACTION_VIEW, Uri.parse("tramkien://schedule?date=$dateIsoStr&sessionId=${session.id}")).apply {
                setClass(context, MainActivity::class.java)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val cardPending = PendingIntent.getActivity(
                context,
                (appWidgetId * 100) + (col - 1) * 4 + row,
                cardIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(id(""), cardPending)
        }

        fun simplifyRoom(rawRoom: String): String {
            var room = rawRoom.trim()
            if (room.isEmpty()) return ""
            room = room.replace(Regex("\\(.*?\\)"), "").trim()
            room = room.replace(Regex("^[Pp]\\.([A-Za-z0-9]+)"), "P$1")
            return room.trim()
        }

        fun truncatePreserveSuffix(text: String, maxLength: Int): String {
            if (text.length <= maxLength) return text
            val regex = Regex("(.*?)\\s+([0-9]+|[IVXLCDM]+)$", RegexOption.IGNORE_CASE)
            val match = regex.matchEntire(text)
            return if (match != null) {
                val prefix = match.groupValues[1]
                val suffix = match.groupValues[2]
                val budget = maxLength - suffix.length - 2
                if (budget > 3) {
                    "${prefix.substring(0, budget)}…$suffix"
                } else {
                    "${text.substring(0, maxLength - 1)}…"
                }
            } else {
                "${text.substring(0, maxLength - 1)}…"
            }
        }

        fun getVietnameseWeekdayAbbr(epochMs: Long): String {
            val cal = Calendar.getInstance(TimeZone.getTimeZone(VN_TIMEZONE_ID)).apply {
                timeInMillis = epochMs
            }
            return when (cal.get(Calendar.DAY_OF_WEEK)) {
                Calendar.MONDAY -> "T2"
                Calendar.TUESDAY -> "T3"
                Calendar.WEDNESDAY -> "T4"
                Calendar.THURSDAY -> "T5"
                Calendar.FRIDAY -> "T6"
                Calendar.SATURDAY -> "T7"
                Calendar.SUNDAY -> "CN"
                else -> ""
            }
        }

        fun readSnapshotJson(context: Context): JSONObject? {
            val primaryFile = File(context.filesDir, SNAPSHOT_FILE_NAME)
            val targetFile = if (primaryFile.exists()) {
                primaryFile
            } else {
                val fallbackFile = File(context.noBackupFilesDir, SNAPSHOT_FILE_NAME)
                if (fallbackFile.exists()) fallbackFile else null
            } ?: return null

            return try {
                val jsonStr = targetFile.readText(Charsets.UTF_8)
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

        fun parseSessions(jsonObj: JSONObject?): List<SessionData> {
            if (jsonObj == null) return emptyList()
            val sessionsArray = jsonObj.optJSONArray("sessions") ?: return emptyList()
            val list = mutableListOf<SessionData>()

            for (i in 0 until sessionsArray.length()) {
                val item = sessionsArray.optJSONObject(i) ?: continue
                val id = item.optInt("id", 0)
                val kind = item.optString("kind", "class")
                val subject = item.optString("subject", "")
                val shortName = item.optString("short", "")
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
                        startMs = startMs,
                        endMs = endMs,
                        room = room,
                        teacher = teacher,
                        seat = seat,
                        color = color,
                        endEstimated = endEstimated,
                        abbr = item.optString("abbr", "")
                    )
                )
            }
            return list
        }

        fun scheduleNextAlarm(context: Context, sessions: List<SessionData>) {
            val nowMs = System.currentTimeMillis()
            val vnTz = TimeZone.getTimeZone(VN_TIMEZONE_ID)

            val calMidnight = Calendar.getInstance(vnTz).apply {
                timeInMillis = nowMs
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                add(Calendar.DAY_OF_MONTH, 1)
            }
            val midnightMs = calMidnight.timeInMillis

            var nextWakeMs = midnightMs

            for (s in sessions) {
                if (s.startMs > nowMs && s.startMs < nextWakeMs) {
                    nextWakeMs = s.startMs
                }
                if (s.endMs > nowMs && s.endMs < nextWakeMs) {
                    nextWakeMs = s.endMs
                }
            }

            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, ThreeDaysScheduleWidgetProvider::class.java).apply {
                action = ACTION_UPDATE_WIDGET_THREE_DAYS
            }
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                ALARM_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, nextWakeMs, pendingIntent)
                } else {
                    alarmManager.set(AlarmManager.RTC_WAKEUP, nextWakeMs, pendingIntent)
                }
            } catch (e: Exception) {
                // Ignore security exceptions
            }
        }
    }
}
