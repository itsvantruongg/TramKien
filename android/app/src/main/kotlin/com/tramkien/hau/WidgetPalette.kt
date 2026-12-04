package com.tramkien.hau

import android.content.Context
import android.graphics.Color
import android.os.Build
import android.graphics.Typeface
import android.text.SpannableString
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextPaint
import android.text.style.LeadingMarginSpan
import android.text.style.StyleSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date

/**
 * Bảng màu chung cho widget 3 Ngày / Tháng, đồng bộ với iOS (ScheduleWidgetKit.swift → WidgetPalette).
 * Màu môn chỉ dùng cho chấm / điểm đánh dấu; chữ luôn trung tính
 * (chữ chính ≥ 7:1, chữ phụ/mờ ≥ 4.5:1, chấm màu ≥ 3:1 so với nền).
 */
class WidgetPalette(val dark: Boolean) {
    val t1: Int = Color.parseColor(if (dark) "#F1EFE8" else "#1F1F1E")
    val t2: Int = Color.parseColor(if (dark) "#B4B2A9" else "#5F5E5A")
    val t3: Int = Color.parseColor(if (dark) "#96948C" else "#6B6A65")
    val line: Int = Color.parseColor(if (dark) "#45443F" else "#E2E1DC")
    val acc: Int = Color.parseColor(if (dark) "#8CB8F2" else "#0B5CAD")
    val exam: Int = Color.parseColor(if (dark) "#FF9A8F" else "#B42318")
    val examTint: Int = Color.parseColor(if (dark) "#3B2523" else "#FDECEA")
    val ok: Int = Color.parseColor(if (dark) "#6FD39A" else "#1E7A46")
    /** 8 màu lạnh cho môn học (màu đỏ/ấm chỉ dành cho lịch thi), dùng chung mọi widget */
    private val subjects: List<Int> = (
        if (dark) listOf("#7FAEFF", "#4FD1A1", "#B79BFF", "#5EEAD4", "#67E8F9", "#A5B4FC", "#7DD3FC", "#D8B4FE")
        else listOf("#2563EB", "#059669", "#7C3AED", "#0D9488", "#0891B2", "#4338CA", "#0369A1", "#9333EA")
        ).map { Color.parseColor(it) }

    /** Ngày của tháng trước/sau trong lưới tháng: chữ và chấm mờ */
    val otherText: Int = (t3 and 0x00FFFFFF) or (0x8C shl 24)
    val otherDot: Int = (t3 and 0x00FFFFFF) or (0x73 shl 24)
    /** Chủ nhật trong lưới tháng: cam; Chủ nhật của tháng trước/sau thì mờ */
    val sun: Int = Color.parseColor(if (dark) "#FB923C" else "#C2410C")
    val otherSun: Int = (sun and 0x00FFFFFF) or (0x73 shl 24)

    fun subject(index: Int): Int = subjects[((index % subjects.size) + subjects.size) % subjects.size]

    /**
     * Tô màu cho cả giao diện sáng và tối. Android 12+ gửi cả 2 màu, màn hình chính tự chọn
     * khi người dùng đổi sáng/tối (widget không được báo nên không tự vẽ lại);
     * máy cũ hơn dùng màu của giao diện hiện tại.
     */
    fun color(views: RemoteViews, viewId: Int, method: String, pick: (WidgetPalette) -> Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setColorInt(viewId, method, pick(LIGHT), pick(DARK))
        } else {
            views.setInt(viewId, method, pick(this))
        }
    }

    fun text(views: RemoteViews, viewId: Int, pick: (WidgetPalette) -> Int) =
        color(views, viewId, "setTextColor", pick)

    /** Nhãn THI bo góc (ô chữ riêng trong layout): hiện khi là ca thi, màu theo giao diện sáng/tối */
    fun bindExamTag(views: RemoteViews, tagId: Int, isExam: Boolean) {
        views.setViewVisibility(tagId, if (isExam) View.VISIBLE else View.GONE)
        if (!isExam) return
        text(views, tagId) { it.exam }
        // drawable/ và drawable-night/ cùng tên: màn hình chính tự chọn theo sáng/tối
        views.setInt(tagId, "setBackgroundResource", R.drawable.widget_exam_tag_bg)
    }

    /**
     * Tên môn nằm chung khung với nhãn THI (nhãn đè góc trái): ca thi thì dòng đầu thụt vào đúng bề rộng nhãn
     * + [gapDp], dòng thứ 2 dùng hết bề ngang thay vì bị ép thành cột hẹp bên cạnh nhãn.
     * [tagSp] phải bằng cỡ chữ của ô nhãn (layout: 8.5sp, đậm, giãn chữ 0.04, đệm ngang 4dp mỗi bên).
     */
    fun nameAfterTag(context: Context, name: CharSequence, isExam: Boolean, tagSp: Float, gapDp: Float): CharSequence {
        if (!isExam) return name
        val dm = context.resources.displayMetrics
        val paint = TextPaint().apply {
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, tagSp, dm)
            letterSpacing = 0.04f
        }
        val indent = paint.measureText("THI") + TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 8f + gapDp, dm)
        return SpannableString(name).apply {
            setSpan(LeadingMarginSpan.Standard(Math.ceil(indent.toDouble()).toInt(), 0), 0, length, Spanned.SPAN_INCLUSIVE_INCLUSIVE)
        }
    }

    /** Giờ in đậm; màu do nơi gọi tô bằng [text] để đổi được theo sáng/tối */
    fun boldTime(time: String): CharSequence {
        val sb = SpannableStringBuilder(time)
        sb.setSpan(StyleSpan(Typeface.BOLD), 0, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        return sb
    }

    enum class RowState { PAST, NOW, NEXT }

    companion object {
        private val LIGHT = WidgetPalette(false)
        private val DARK = WidgetPalette(true)

        fun rowState(startMs: Long, endMs: Long, nowMs: Long): RowState = when {
            endMs <= nowMs -> RowState.PAST
            startMs <= nowMs -> RowState.NOW
            else -> RowState.NEXT
        }

        /** Ưu tiên ca thi khi không đủ chỗ, rồi xếp lại theo giờ (đồng bộ iOS) */
        fun <T> pickVisible(items: List<T>, limit: Int, isExam: (T) -> Boolean, startMs: (T) -> Long): List<T> {
            val exams = items.filter(isExam).take(limit)
            val classes = items.filterNot(isExam).take(maxOf(0, limit - exams.size))
            return (exams + classes).sortedBy(startMs)
        }

        /** "+2 môn · đến 19h15": số môn bị ẩn và giờ kết thúc lịch của ngày */
        fun moreLabel(hidden: Int, dayEndMs: Long, timeFormat: SimpleDateFormat): String? {
            if (hidden <= 0) return null
            return "+$hidden môn · đến ${timeFormat.format(Date(dayEndMs)).replace(":", "h")}"
        }
    }
}
