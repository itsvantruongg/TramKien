package com.tramkien.hau

import android.graphics.Color
import android.graphics.Typeface
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.BackgroundColorSpan
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import java.text.SimpleDateFormat
import java.util.Date

/**
 * Bảng màu chung cho widget 3 Ngày / Tháng, đồng bộ với iOS (ScheduleWidgetKit.swift → WidgetPalette).
 * Màu môn chỉ dùng cho chấm / điểm đánh dấu; chữ luôn trung tính
 * (chữ chính ≥ 7:1, chữ phụ/mờ ≥ 4.5:1, chấm màu ≥ 3:1 so với nền).
 */
class WidgetPalette(dark: Boolean) {
    val t1: Int = Color.parseColor(if (dark) "#F1EFE8" else "#1F1F1E")
    val t2: Int = Color.parseColor(if (dark) "#B4B2A9" else "#5F5E5A")
    val t3: Int = Color.parseColor(if (dark) "#96948C" else "#6B6A65")
    val line: Int = Color.parseColor(if (dark) "#45443F" else "#E2E1DC")
    val acc: Int = Color.parseColor(if (dark) "#8CB8F2" else "#0B5CAD")
    val exam: Int = Color.parseColor(if (dark) "#FF9A8F" else "#B42318")
    val examTint: Int = Color.parseColor(if (dark) "#3B2523" else "#FDECEA")
    val ok: Int = Color.parseColor(if (dark) "#6FD39A" else "#1E7A46")
    private val subjects: List<Int> = (
        if (dark) listOf("#7FAEFF", "#4FD1A1", "#B79BFF", "#4FD3E0", "#FFA36B", "#F48FC6", "#C3D15A", "#97A8FF")
        else listOf("#2F6FDB", "#11845B", "#7A4FD6", "#0B7F8E", "#C2410C", "#B5367A", "#5F6E0E", "#3D57E0")
        ).map { Color.parseColor(it) }

    fun subject(index: Int): Int = subjects[((index % subjects.size) + subjects.size) % subjects.size]

    /** Tên môn, kèm nhãn THI phía trước nếu là ca thi */
    fun nameWithExamTag(name: String, isExam: Boolean, nameColor: Int): CharSequence {
        val sb = SpannableStringBuilder()
        if (isExam) {
            val start = sb.length
            sb.append(" THI ")
            sb.setSpan(ForegroundColorSpan(exam), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            sb.setSpan(BackgroundColorSpan(examTint), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            sb.setSpan(StyleSpan(Typeface.BOLD), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            sb.setSpan(RelativeSizeSpan(0.8f), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            sb.append(" ")
        }
        val nameStart = sb.length
        sb.append(name)
        sb.setSpan(ForegroundColorSpan(nameColor), nameStart, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        return sb
    }

    /** "12:05" đậm + phòng màu phụ + "✓" khi đã qua */
    fun timeRoom(time: String, room: String, state: RowState): CharSequence {
        val sb = SpannableStringBuilder()
        sb.append(time)
        val timeColor = when (state) {
            RowState.NOW -> acc
            RowState.PAST -> t3
            RowState.NEXT -> t1
        }
        sb.setSpan(ForegroundColorSpan(timeColor), 0, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        sb.setSpan(StyleSpan(Typeface.BOLD), 0, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (room.isNotEmpty()) {
            val start = sb.length
            sb.append("  ").append(room)
            sb.setSpan(ForegroundColorSpan(if (state == RowState.PAST) t3 else t2), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        if (state == RowState.PAST) {
            val start = sb.length
            sb.append(" ✓")
            sb.setSpan(ForegroundColorSpan(ok), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            sb.setSpan(StyleSpan(Typeface.BOLD), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        return sb
    }

    enum class RowState { PAST, NOW, NEXT }

    companion object {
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
