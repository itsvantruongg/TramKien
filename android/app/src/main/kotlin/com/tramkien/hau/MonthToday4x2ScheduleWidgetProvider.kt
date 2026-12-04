package com.tramkien.hau

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.UiModeManager
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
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
 * SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: BƯỚC 3 - WIDGET THÁNG + HÔM NAY (4x2)
 *
 * Yêu cầu:
 * 1. Đọc bản chụp lịch JSON widget_schedule_snapshot.json từ vùng chia sẻ file.
 * 2. Nửa trái: Lưới tháng 7 cột x 6 hàng, nút chuyển tháng ‹ ›, hôm nay nền tròn accent,
 *    chấm học màu phụ 3dp, chấm đỏ thi 3dp. Hôm nay có thi: chấm đỏ nằm DƯỚI vòng tròn accent.
 * 3. Nửa phải: Header "Thứ, dd/MM" và "N môn", tối đa 2 thẻ môn (mỗi thẻ 2 dòng).
 *    ƯU TIÊN LỊCH THI: Lịch thi chưa diễn ra trong ngày LUÔN ĐƯỢC ƯU TIÊN vào 1 trong 2 thẻ.
 *    Footer "+N môn nữa" nếu N > 0.
 * 4. Nút ‹ ›: Lưu monthOffset trong shared storage, tự động reset về tháng hiện tại lúc 00:00.
 * 5. Tuân thủ AC-08 (không hardcode mốc giờ dạng \\b\\d{1,2}:\\d{2}\\b).
 */
typealias MonthWidgetProvider = MonthToday4x2ScheduleWidgetProvider

class MonthToday4x2ScheduleWidgetProvider : AppWidgetProvider() {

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
        val thisWidget = ComponentName(context, MonthToday4x2ScheduleWidgetProvider::class.java)

        when (action) {
            ACTION_MONTH_PREV, ACTION_MONTH_NEXT -> {
                // Đã lược bỏ tính năng chuyển tháng theo yêu cầu người dùng
            }
            Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> {
                // Tự động reset monthOffset về 0 khi sang ngày mới lúc 00:00
                resetAllMonthOffsets(context)
                val appWidgetIds = appWidgetManager.getAppWidgetIds(thisWidget)
                for (id in appWidgetIds) {
                    updateAppWidget(context, appWidgetManager, id)
                }
            }
            AppWidgetManager.ACTION_APPWIDGET_UPDATE,
            ACTION_UPDATE_WIDGET,
            ACTION_UPDATE_WIDGET_COMMON,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_BOOT_COMPLETED -> {
                val appWidgetIds = appWidgetManager.getAppWidgetIds(thisWidget)
                for (id in appWidgetIds) {
                    updateAppWidget(context, appWidgetManager, id)
                }
            }
        }
    }

    companion object {
        const val ACTION_UPDATE_WIDGET = "com.tramkien.hau.ACTION_UPDATE_WIDGET_MONTH_TODAY"
        const val ACTION_UPDATE_WIDGET_COMMON = "com.tramkien.hau.ACTION_UPDATE_WIDGET"
        const val ACTION_MONTH_PREV = "com.tramkien.hau.ACTION_MONTH_PREV"
        const val ACTION_MONTH_NEXT = "com.tramkien.hau.ACTION_MONTH_NEXT"

        private const val PREFS_NAME = "widget_month_today_prefs"
        private const val KEY_MONTH_OFFSET_PREFIX = "month_offset_"
        private const val SNAPSHOT_FILE_NAME = "widget_schedule_snapshot.json"
        private const val VN_TIMEZONE_ID = "Asia/Ho_Chi_Minh"
        private const val ALARM_REQUEST_CODE = 402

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

        fun getMonthOffset(context: Context, appWidgetId: Int): Int {
            return 0
        }

        fun setMonthOffset(context: Context, appWidgetId: Int, offset: Int) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putInt("$KEY_MONTH_OFFSET_PREFIX$appWidgetId", offset).apply()
        }

        fun resetAllMonthOffsets(context: Context) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().clear().apply()
        }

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
            val views = RemoteViews(context.packageName, R.layout.widget_schedule_month_today_4x2)
            val nowMs = System.currentTimeMillis()
            val vnTz = TimeZone.getTimeZone(VN_TIMEZONE_ID)
            val timeFormat = SimpleDateFormat("HH:mm", Locale.getDefault()).apply { timeZone = vnTz }
            val dateFormatIso = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).apply { timeZone = vnTz }
            val dateFormatDdMm = SimpleDateFormat("dd/MM", Locale.getDefault()).apply { timeZone = vnTz }

            val isDark = isSystemDarkMode(context)

            // Luôn hiển thị tháng hiện tại (offset = 0)

            // Deep link chung khi tap vào widget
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
            views.setOnClickPendingIntent(R.id.today_empty_container, rootPending)
            views.setOnClickPendingIntent(R.id.today_empty_title, rootPending)
            views.setOnClickPendingIntent(R.id.today_empty_subtitle, rootPending)
            views.setOnClickPendingIntent(R.id.today_header_date, rootPending)
            views.setOnClickPendingIntent(R.id.today_header_count, rootPending)

            // Đọc snapshot
            val snapshotObj = readSnapshotJson(context)
            val allSessions = if (snapshotObj != null && snapshotObj.optInt("version", 0) == 1) {
                parseSessions(snapshotObj)
            } else {
                emptyList()
            }

            val monthOffset = getMonthOffset(context, appWidgetId)

            // ==================== NỬA TRÁI: LƯỚI THÁNG ====================
            val calTarget = Calendar.getInstance(vnTz).apply {
                timeInMillis = nowMs
                add(Calendar.MONTH, monthOffset)
                set(Calendar.DAY_OF_MONTH, 1)
            }
            val targetYear = calTarget.get(Calendar.YEAR)
            val targetMonth = calTarget.get(Calendar.MONTH) + 1 // 1..12
            val daysInMonth = calTarget.getActualMaximum(Calendar.DAY_OF_MONTH)

            views.setTextViewText(R.id.month_title, "Tháng $targetMonth/$targetYear")

            // Weekday bắt đầu từ Thứ Hai: Calendar.MONDAY = 2, SUNDAY = 1
            val firstDayDow = calTarget.get(Calendar.DAY_OF_WEEK)
            val emptyLeading = if (firstDayDow == Calendar.SUNDAY) 6 else firstDayDow - Calendar.MONDAY

            val calNow = Calendar.getInstance(vnTz).apply { timeInMillis = nowMs }
            val nowYear = calNow.get(Calendar.YEAR)
            val nowMonth = calNow.get(Calendar.MONTH) + 1
            val nowDay = calNow.get(Calendar.DAY_OF_MONTH)

            val palette = WidgetPalette(isDark)
            val dayMs = 86_400_000L

            // Đánh dấu ngày có học / có thi bằng phép so sánh mili-giây (múi giờ VN không đổi giờ theo mùa)
            val monthStartMs = (calTarget.clone() as Calendar).apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            // Lưới gồm cả ngày tháng trước (hàng đầu) và tháng sau (hàng cuối), chữ và chấm màu xám
            val weeks = (emptyLeading + daysInMonth + 6) / 7
            val cellCount = weeks * 7
            val gridStartMs = monthStartMs - emptyLeading * dayMs
            val cellHasClass = BooleanArray(cellCount)
            val cellHasExam = BooleanArray(cellCount)
            for (s in allSessions) {
                if (s.startMs < gridStartMs || s.startMs >= gridStartMs + cellCount * dayMs) continue
                val i = ((s.startMs - gridStartMs) / dayMs).toInt()
                if (s.kind == "exam") cellHasExam[i] = true else cellHasClass[i] = true
            }
            for (r in 0 until 6) {
                val rowId = context.resources.getIdentifier("month_row_$r", "id", context.packageName)
                if (rowId != 0) views.setViewVisibility(rowId, if (r < weeks) View.VISIBLE else View.GONE)
            }

            palette.text(views, R.id.month_weekday_6) { p -> p.sun }

            // Duyệt 6 hàng x 7 cột = 42 ô
            for (idx in 0 until 42) {
                val r = idx / 7
                val c = idx % 7
                val cellId = context.resources.getIdentifier("cell_${r}_${c}", "id", context.packageName)
                val textId = context.resources.getIdentifier("cell_text_${r}_${c}", "id", context.packageName)
                val todayTextId = context.resources.getIdentifier("cell_today_text_${r}_${c}", "id", context.packageName)
                val dotId = context.resources.getIdentifier("cell_dot_${r}_${c}", "id", context.packageName)
                val dotClassId = context.resources.getIdentifier("cell_dotc_${r}_${c}", "id", context.packageName)
                val dotExamId = context.resources.getIdentifier("cell_dote_${r}_${c}", "id", context.packageName)

                if (idx >= cellCount) {
                    views.setTextViewText(textId, "")
                    views.setViewVisibility(todayTextId, View.GONE)
                    views.setViewVisibility(dotId, View.GONE)
                    views.setOnClickPendingIntent(cellId, null)
                    continue
                }

                val cellCal = Calendar.getInstance(vnTz).apply { timeInMillis = gridStartMs + idx * dayMs }
                val y = cellCal.get(Calendar.YEAR)
                val m = cellCal.get(Calendar.MONTH) + 1
                val d = cellCal.get(Calendar.DAY_OF_MONTH)
                val isOtherMonth = m != targetMonth
                val isToday = (y == nowYear && m == nowMonth && d == nowDay)
                if (isToday) {
                    views.setViewVisibility(textId, View.GONE)
                    views.setViewVisibility(todayTextId, View.VISIBLE)
                    views.setTextViewText(todayTextId, "$d")
                } else {
                    views.setViewVisibility(textId, View.VISIBLE)
                    views.setViewVisibility(todayTextId, View.GONE)
                    views.setTextViewText(textId, "$d")
                    palette.text(views, textId) { p -> when {
                        isOtherMonth -> if (c == 6) p.otherSun else p.otherText
                        c == 6 -> p.sun
                        else -> p.t1
                    } }
                }

                // Tối đa 2 chấm: xanh = có học, đỏ = có thi; ngày tháng khác thì cả hai màu xám
                val hasClass = cellHasClass[idx]
                val hasExam = cellHasExam[idx]
                views.setViewVisibility(dotClassId, if (hasClass) View.VISIBLE else View.GONE)
                views.setViewVisibility(dotExamId, if (hasExam) View.VISIBLE else View.GONE)
                palette.color(views, dotClassId, "setColorFilter") { p -> if (isOtherMonth) p.otherDot else p.acc }
                palette.color(views, dotExamId, "setColorFilter") { p -> if (isOtherMonth) p.otherDot else p.exam }
                // Giữ chỗ dòng chấm (INVISIBLE) để số ngày không lịch thẳng hàng với ngày có lịch
                views.setViewVisibility(dotId, if (hasClass || hasExam) View.VISIBLE else View.INVISIBLE)
                // Tháng 6 hàng: bỏ khoảng giữa số và chấm cho vừa chiều cao
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    views.setViewLayoutMargin(dotId, RemoteViews.MARGIN_TOP, if (weeks >= 6) 0f else 1f, TypedValue.COMPLEX_UNIT_DIP)
                }

                val dateIsoStr = String.format(Locale.US, "%04d-%02d-%02d", y, m, d)
                val dayIntent = Intent(Intent.ACTION_VIEW, Uri.parse("tramkien://schedule?date=$dateIsoStr")).apply {
                    setClass(context, MainActivity::class.java)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val dayPending = PendingIntent.getActivity(
                    context,
                    (appWidgetId * 100) + idx,
                    dayIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(cellId, dayPending)
            }

            // ==================== NỬA PHẢI: HÔM NAY ====================
            views.setTextViewText(R.id.today_header_date, "Hôm nay ${dateFormatDdMm.format(Date(nowMs))}")
            palette.text(views, R.id.today_header_date) { p -> p.acc }
            palette.text(views, R.id.today_header_count) { p -> p.t2 }

            val rowIds = (1..5).map { n -> context.resources.getIdentifier("today_row_$n", "id", context.packageName) }
            fun hideAllRows() = rowIds.forEach { views.setViewVisibility(it, View.GONE) }
            listOf(R.id.today_past_line, R.id.today_done_line, R.id.today_section_label, R.id.today_overflow_footer)
                .forEach { views.setViewVisibility(it, View.GONE) }

            if (snapshotObj == null || snapshotObj.optInt("version", 0) != 1) {
                views.setTextViewText(R.id.today_header_count, "")
                hideAllRows()
                views.setViewVisibility(R.id.today_cards_container, View.GONE)
                views.setViewVisibility(R.id.today_empty_container, View.VISIBLE)
                views.setTextViewText(R.id.today_empty_title, "Đăng nhập để xem lịch")
                views.setTextViewText(R.id.today_empty_subtitle, "")
            } else {
                val todayStartMs = Calendar.getInstance(vnTz).apply {
                    timeInMillis = nowMs
                    set(Calendar.HOUR_OF_DAY, 0)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
                val sorted = allSessions.sortedBy { it.startMs }
                fun sessionsOfDay(start: Long) = sorted.filter { it.startMs >= start && it.startMs < start + dayMs }
                fun subjectCount(list: List<SessionData>) = list.map { it.subject.trim() }.toSet().size

                val today = sessionsOfDay(todayStartMs)
                val remaining = today.filter { it.endMs > nowMs }
                val past = today.filter { it.endMs <= nowMs }
                views.setTextViewText(R.id.today_header_count, if (today.isEmpty()) "" else "${subjectCount(today)} môn")

                var rows: List<SessionData> = emptyList()
                var moreText: String? = null
                // Mỗi môn chiếm 2 hàng (giờ…phòng, tên). Widget Android chứa được 9 hàng kể cả tiêu đề:
                // tối đa 3 môn, phần dư dồn vào "+N môn · đến …"
                val lineBudget = 9
                var useFullNames = false
                var nameLines = 1
                if (remaining.isNotEmpty()) {
                    if (past.isNotEmpty()) {
                        views.setTextViewText(R.id.today_past_line, "✓ ${subjectCount(past)} môn đã xong")
                        palette.text(views, R.id.today_past_line) { p -> p.ok }
                        views.setViewVisibility(R.id.today_past_line, View.VISIBLE)
                    }
                    val maxRows = rowLimit(remaining.size, 1 + (if (past.isEmpty()) 0 else 1), lineBudget)
                    rows = if (remaining.size > maxRows) {
                        WidgetPalette.pickVisible(remaining, maxRows, { it.kind == "exam" }, { it.startMs })
                    } else remaining
                    moreText = WidgetPalette.moreLabel(remaining.size - rows.size, remaining.last().endMs, timeFormat)
                    // Hôm nay: luôn tên đầy đủ
                    useFullNames = true
                } else {
                    if (today.isNotEmpty()) {
                        views.setTextViewText(R.id.today_done_line, "✓ Xong ${subjectCount(today)} môn hôm nay")
                        palette.text(views, R.id.today_done_line) { p -> p.ok }
                        views.setViewVisibility(R.id.today_done_line, View.VISIBLE)
                    }
                    for (offset in 1..7) {
                        val start = todayStartMs + offset * dayMs
                        val list = sessionsOfDay(start)
                        if (list.isEmpty()) continue
                        val wk = getVietnameseWeekdayAbbr(start)
                        val ddMm = dateFormatDdMm.format(Date(start))
                        views.setTextViewText(R.id.today_section_label, if (offset == 1) "Ngày mai · $wk $ddMm" else "$wk $ddMm")
                        palette.text(views, R.id.today_section_label) { p -> p.t3 }
                        views.setViewVisibility(R.id.today_section_label, View.VISIBLE)
                        // Hôm nay đã học xong, hiện ngày kế tiếp: tối đa 2 môn, tên đầy đủ, tối đa 2 dòng;
                        // còn lại dồn vào "+N môn · đến …" (Android cao hơn iOS nên không cần viết tắt)
                        useFullNames = true
                        nameLines = 2
                        val maxRows = 2
                        rows = if (list.size > maxRows) {
                            WidgetPalette.pickVisible(list, maxRows, { it.kind == "exam" }, { it.startMs })
                        } else list
                        moreText = WidgetPalette.moreLabel(list.size - rows.size, list.last().endMs, timeFormat)
                        break
                    }
                }

                if (rows.isEmpty() && remaining.isEmpty()) {
                    // Không có lịch 7 ngày tới
                    hideAllRows()
                    views.setViewVisibility(R.id.today_cards_container, View.GONE)
                    views.setViewVisibility(R.id.today_empty_container, View.VISIBLE)
                    views.setTextViewText(
                        R.id.today_empty_title,
                        if (today.isEmpty()) "Hôm nay không có lịch" else "✓ Xong ${subjectCount(today)} môn hôm nay"
                    )
                    views.setTextViewText(R.id.today_empty_subtitle, "Không có lịch 7 ngày tới")
                } else {
                    views.setViewVisibility(R.id.today_empty_container, View.GONE)
                    views.setViewVisibility(R.id.today_cards_container, View.VISIBLE)
                    for ((i, rowId) in rowIds.withIndex()) {
                        val s = rows.getOrNull(i)
                        if (s == null) {
                            views.setViewVisibility(rowId, View.GONE)
                        } else {
                            bindTodayRow(
                                context, views, i + 1, s, nowMs, timeFormat, palette, useFullNames, nameLines,
                                isFirst = i == 0, isLast = i == rows.size - 1
                            )
                            views.setViewVisibility(rowId, View.VISIBLE)
                        }
                    }
                    if (moreText != null) {
                        views.setTextViewText(R.id.today_overflow_footer, moreText)
                        palette.text(views, R.id.today_overflow_footer) { p -> p.t2 }
                        views.setViewVisibility(R.id.today_overflow_footer, View.VISIBLE)
                    }
                }
            }

            if (preview != null) { preview(views); return }
            appWidgetManager.updateAppWidget(appWidgetId, views)
            scheduleNextAlarm(context, allSessions)
        }

        /** Số môn tối đa: mỗi môn 2 hàng, tối đa 3 môn, cộng 1 hàng "+N môn" khi còn môn bị ẩn */
        private fun rowLimit(n: Int, fixedLines: Int, budget: Int): Int {
            var r = minOf(3, n)
            while (r > 1) {
                val more = if (n > r) 1 else 0
                if (fixedLines + more + 2 * r <= budget) return r
                r--
            }
            return maxOf(1, r)
        }

        /** Một môn trong khối hôm nay: dòng thời gian, hàng 1 giờ … phòng, hàng 2 (THI) tên môn */
        private fun bindTodayRow(
            context: Context,
            views: RemoteViews,
            n: Int,
            session: SessionData,
            nowMs: Long,
            timeFormat: SimpleDateFormat,
            palette: WidgetPalette,
            fullName: Boolean,
            nameLines: Int,
            isFirst: Boolean,
            isLast: Boolean
        ) {
            fun id(suffix: String) = context.resources.getIdentifier("today_row_$n$suffix", "id", context.packageName)
            val isExam = session.kind == "exam"
            val state = WidgetPalette.rowState(session.startMs, session.endMs, nowMs)

            // Điểm dòng thời gian: rỗng viền màu môn (sắp tới), đặc màu nhấn (đang học), đặc xám (đã qua)
            val markerId = id("_dot")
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
            palette.color(views, id("_line_top"), "setBackgroundColor") { p -> p.line }
            palette.color(views, id("_line_bottom"), "setBackgroundColor") { p -> p.line }
            views.setViewVisibility(id("_line_top"), if (isFirst) View.INVISIBLE else View.VISIBLE)
            views.setViewVisibility(id("_line_bottom"), if (isLast) View.INVISIBLE else View.VISIBLE)

            // Hàng 1: giờ (trái) … phòng (phải), không bao giờ bị "…"
            views.setTextViewText(id("_time"), timeFormat.format(Date(session.startMs)))
            palette.text(views, id("_time")) { p -> when (state) {
                WidgetPalette.RowState.NOW -> p.acc
                WidgetPalette.RowState.PAST -> p.t3
                WidgetPalette.RowState.NEXT -> p.t1
            } }
            val room = ThreeDaysScheduleWidgetProvider.simplifyRoom(session.room)
            views.setTextViewText(id("_room"), room)
            palette.text(views, id("_room")) { p -> if (state == WidgetPalette.RowState.PAST) p.t3 else p.t2 }
            views.setViewVisibility(id("_room"), if (room.isEmpty()) View.GONE else View.VISIBLE)

            // Hàng 2: (THI) tên môn — hôm nay tên đầy đủ 1 dòng; ngày kế tiếp ≤ 2 môn tên đầy đủ 2 dòng, > 2 môn viết tắt.
            // Ca thi thì nhãn THI đè góc trái,
            // dòng đầu của tên thụt vào chừa chỗ, dòng 2 dùng hết bề ngang
            val short = if (session.shortName.trim().isNotEmpty()) session.shortName.trim() else session.subject.trim()
            val name = if (fullName) truncatePreserveSuffix(session.subject.trim(), 48) else session.abbr.trim().ifEmpty { short }
            views.setTextViewText(id("_name"), palette.nameAfterTag(context, name, isExam, 8.5f, 4f))
            views.setInt(id("_name"), "setMaxLines", nameLines)
            palette.text(views, id("_name")) { p -> if (state == WidgetPalette.RowState.PAST) p.t3 else p.t1 }
            palette.bindExamTag(views, id("_tag"), isExam)

            val vnTz = TimeZone.getTimeZone(VN_TIMEZONE_ID)
            val isoFormat = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).apply { timeZone = vnTz }
            val dateIso = isoFormat.format(Date(session.startMs))
            val clickIntent = Intent(Intent.ACTION_VIEW, Uri.parse("tramkien://schedule?date=$dateIso&sessionId=${session.id}")).apply {
                setClass(context, MainActivity::class.java)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pending = PendingIntent.getActivity(
                context,
                session.id + 1000,
                clickIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(id(""), pending)
        }

        private fun scheduleNextAlarm(context: Context, sessions: List<SessionData>) {
            val nowMs = System.currentTimeMillis()
            val vnTz = TimeZone.getTimeZone(VN_TIMEZONE_ID)
            val cal = Calendar.getInstance(vnTz).apply {
                timeInMillis = nowMs
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val midnightMs = cal.timeInMillis

            var nextTriggerMs: Long? = null
            for (s in sessions) {
                if (s.startMs > nowMs && (nextTriggerMs == null || s.startMs < nextTriggerMs)) {
                    nextTriggerMs = s.startMs
                }
                if (s.endMs > nowMs && (nextTriggerMs == null || s.endMs < nextTriggerMs)) {
                    nextTriggerMs = s.endMs
                }
            }

            val triggerMs = if (nextTriggerMs != null && nextTriggerMs < midnightMs) {
                nextTriggerMs
            } else {
                midnightMs
            }

            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, MonthToday4x2ScheduleWidgetProvider::class.java).apply {
                action = ACTION_UPDATE_WIDGET
            }
            val pending = PendingIntent.getBroadcast(
                context,
                ALARM_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pending)
                } else {
                    alarmManager.set(AlarmManager.RTC_WAKEUP, triggerMs, pending)
                }
            } catch (_: SecurityException) {
            }
        }

        private fun readSnapshotJson(context: Context): JSONObject? {
            val file = File(context.filesDir, SNAPSHOT_FILE_NAME)
            val candidate = if (file.exists()) file else File(context.noBackupFilesDir, SNAPSHOT_FILE_NAME)
            if (!candidate.exists()) return null
            return try {
                val text = candidate.readText()
                val obj = JSONObject(text)
                if (obj.optInt("version", 0) != 1) return null
                if (!WidgetIds.ownerMatches(context, obj)) return null
                val genAt = obj.optLong("generatedAt", 0L)
                val maxAgeMs = 180L * 24 * 60 * 60 * 1000
                if (genAt > 0 && (System.currentTimeMillis() - genAt > maxAgeMs)) return null
                obj
            } catch (_: Exception) {
                null
            }
        }

        private fun parseSessions(obj: JSONObject): List<SessionData> {
            val arr = obj.optJSONArray("sessions") ?: return emptyList()
            val list = mutableListOf<SessionData>()
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                list.add(
                    SessionData(
                        id = item.optInt("id", i),
                        kind = item.optString("kind", "class"),
                        subject = item.optString("subject", ""),
                        shortName = item.optString("short", ""),
                        startMs = item.optLong("startMs", 0L),
                        endMs = item.optLong("endMs", 0L),
                        room = item.optString("room", ""),
                        teacher = if (item.isNull("teacher")) null else item.optString("teacher"),
                        seat = if (item.isNull("seat")) null else item.optString("seat"),
                        color = item.optInt("color", 0),
                        endEstimated = item.optBoolean("endEstimated", false),
                        abbr = item.optString("abbr", "")
                    )
                )
            }
            return list
        }

        fun getVietnameseWeekdayAbbr(epochMs: Long): String {
            val vnTz = TimeZone.getTimeZone(VN_TIMEZONE_ID)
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
