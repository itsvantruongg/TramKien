import WidgetKit
import SwiftUI
import AppIntents

// MARK: - SPEC-UI-AUDIT-WIDGET-PARITY-01: iOS WidgetKit Implementation
// Supports .systemSmall (2x2), .systemMedium (4x2), .systemLarge (4x4 Weekly Grid 8 Ô), and .accessoryRectangular (Lock Screen)

// MARK: - JSON Codable Models for UserDefaults Payload

struct ClassItemPayload: Codable, Hashable {
    let courseName: String
    let classCode: String
    let timeSlot: String
    let room: String
    let teacher: String
    let isCurrentOrNext: Bool?
    let isFinished: Bool?
    let isExam: Bool?

    enum CodingKeys: String, CodingKey {
        case courseName = "course_name"
        case classCode = "class_code"
        case timeSlot = "time_slot"
        case room
        case teacher
        case isCurrentOrNext = "is_current_or_next"
        case isFinished = "is_finished"
        case isExam = "is_exam"
    }
}

struct DaySchedulePayload: Codable, Hashable {
    let dayLabel: String
    let dateStr: String
    let weekdayStr: String
    let isToday: Bool
    let isDimmed: Bool?
    let classes: [ClassItemPayload]

    enum CodingKeys: String, CodingKey {
        case dayLabel = "day_label"
        case dateStr = "date_str"
        case weekdayStr = "weekday_str"
        case isToday = "is_today"
        case isDimmed = "is_dimmed"
        case classes
    }
}

struct ScheduleDataPayload: Codable {
    let updatedAt: String?
    let widgetTitle: String?
    let widgetSubtitle: String?
    let layoutMode: String?
    let days: [DaySchedulePayload]

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case widgetTitle = "widget_title"
        case widgetSubtitle = "widget_subtitle"
        case layoutMode = "layout_mode"
        case days
    }
}

struct ThemeConfigPayload: Codable {
    let layoutMode: String?
    let bgStyle: String?
    let bgColorHex: String?
    let bgOpacity: Double?
    let textPrimaryHex: String?
    let textSecondaryHex: String?
    let accentColorHex: String?
    let borderColorHex: String?
    let showRoom: Bool?
    let showTime: Bool?
    let showTeacher: Bool?
    let showClassCode: Bool?

    enum CodingKeys: String, CodingKey {
        case layoutMode = "layout_mode"
        case bgStyle = "bg_style"
        case bgColorHex = "bg_color_hex"
        case bgOpacity = "bg_opacity"
        case textPrimaryHex = "text_primary_hex"
        case textSecondaryHex = "text_secondary_hex"
        case accentColorHex = "accent_color_hex"
        case borderColorHex = "border_color_hex"
        case showRoom = "show_room"
        case showTime = "show_time"
        case showTeacher = "show_teacher"
        case showClassCode = "show_class_code"
    }
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Snapshot Models

struct SnapshotSessionPayload: Codable {
    let id: Int
    let kind: String // "class" hoặc "exam"
    let subject: String
    let short: String?
    let startMs: Int64
    let endMs: Int64
    let room: String
    let teacher: String?
    let seat: String?
    let color: Int
    let endEstimated: Bool?
    /// Tên viết tắt toàn bộ (Dart sinh), dùng khi ngày có > 2 môn
    var abbr: String? = nil
}

struct SnapshotPayload: Codable {
    let version: Int
    let generatedAt: Int64
    let tz: String?
    let sessions: [SnapshotSessionPayload]
    /// Mã sinh viên sở hữu snapshot; widget chỉ hiện khi trùng tài khoản đang dùng
    var owner: String? = nil
}

struct Today2x2ViewModel {
    let stateType: String // "noSnapshot", "emptyDay", "allFinished", "sessionActive"
    let statusLabel: String // "Đang học", "Đang thi", "Tiếp theo", "Ngày mai", ""
    let subjectName: String
    let displayTitle: String
    let subInfo: String
    let showProgressBar: Bool
    let progress: Double
    let countdownIos: String?
    let isExam: Bool
    let colorIndex: Int
    let endEstimated: Bool
    let deepLinkUrl: String
    let nextSessionLabel: String?
    let nextSessionSubject: String?
    let isNextExam: Bool

    init(
        stateType: String,
        statusLabel: String,
        subjectName: String,
        displayTitle: String,
        subInfo: String,
        showProgressBar: Bool,
        progress: Double,
        countdownIos: String?,
        isExam: Bool,
        colorIndex: Int,
        endEstimated: Bool,
        deepLinkUrl: String,
        nextSessionLabel: String? = nil,
        nextSessionSubject: String? = nil,
        isNextExam: Bool = false
    ) {
        self.stateType = stateType
        self.statusLabel = statusLabel
        self.subjectName = subjectName
        self.displayTitle = displayTitle
        self.subInfo = subInfo
        self.showProgressBar = showProgressBar
        self.progress = progress
        self.countdownIos = countdownIos
        self.isExam = isExam
        self.colorIndex = colorIndex
        self.endEstimated = endEstimated
        self.deepLinkUrl = deepLinkUrl
        self.nextSessionLabel = nextSessionLabel
        self.nextSessionSubject = nextSessionSubject
        self.isNextExam = isNextExam
    }

    var hasSession: Bool {
        return stateType == "sessionActive"
    }

    static func placeholder() -> Today2x2ViewModel {
        Today2x2ViewModel(
            stateType: "noSnapshot",
            statusLabel: "",
            subjectName: "Đăng nhập để xem lịch",
            displayTitle: "Đăng nhập để xem lịch",
            subInfo: "",
            showProgressBar: false,
            progress: 0.0,
            countdownIos: nil,
            isExam: false,
            colorIndex: 0,
            endEstimated: false,
            deepLinkUrl: "tramkien://schedule",
            nextSessionLabel: nil,
            nextSessionSubject: nil,
            isNextExam: false
        )
    }
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: Bước 3 - Month + Today 4x2 Models

struct MonthGridDayPayload: Identifiable {
    var id: String { dateIso }
    let dateIso: String
    let day: Int
    let month: Int
    let year: Int
    let isToday: Bool
    let hasClasses: Bool
    let hasExam: Bool
    let deepLink: String
    /// Ngày của tháng trước / tháng sau lấp ô trống hàng đầu và hàng cuối (chữ và chấm màu xám)
    var isOtherMonth: Bool = false
}

/// Trạng thái một môn trong danh sách widget
enum WidgetRowState {
    case past, now, next
}

/// Một môn trong khối "Hôm nay" của widget Tháng (mỗi môn một dòng, chấm màu không nền)
struct MonthTodayCardItemPayload: Identifiable {
    let id: Int
    let timeStr: String
    let name: String
    let roomStr: String
    let isExam: Bool
    let state: WidgetRowState
    let colorIndex: Int
    let deepLink: String
}

struct MonthToday4x2ViewModel {
    let monthTitle: String
    let weekdayHeaders: [String]
    let cells: [MonthGridDayPayload?]
    /// "Hôm nay 01/12" và "6 môn" (đếm số môn khác nhau)
    let todayTitle: String
    let todayCount: String
    /// "✓ 2 môn đã xong" khi còn môn trong ngày
    let pastLine: String?
    /// "✓ Xong 6 môn hôm nay" khi đã học hết
    let doneLine: String?
    /// "Ngày mai · T4 02/12" khi chuyển sang ngày học tiếp theo
    let sectionLabel: String?
    let rows: [MonthTodayCardItemPayload]
    /// "+2 môn · đến 19h15"
    let moreLabel: String?
    let emptyText: String?
    /// 2 = ít lịch: tên đầy đủ tối đa 2 dòng; 1 = tên viết tắt một dòng
    var nameLines: Int = 1

    static func placeholder() -> MonthToday4x2ViewModel {
        MonthToday4x2ViewModel(
            monthTitle: "Tháng --/----",
            weekdayHeaders: ["T2", "T3", "T4", "T5", "T6", "T7", "CN"],
            cells: Array(repeating: nil, count: 35),
            todayTitle: "Hôm nay",
            todayCount: "",
            pastLine: nil,
            doneLine: nil,
            sectionLabel: nil,
            rows: [],
            moreLabel: nil,
            emptyText: "Đăng nhập để xem lịch"
        )
    }
}

// MARK: - Three Days 4x2 Models (dòng thời gian)

struct ThreeDaysCardItemPayload: Identifiable {
    let id: Int
    let timeStr: String
    let roomStr: String
    let name: String
    let isExam: Bool
    let state: WidgetRowState
    let colorIndex: Int
    let deepLink: String
}

struct ThreeDaysColumnPayload: Identifiable {
    var id: String { dateIso }
    let dateIso: String
    let title: String
    let isToday: Bool
    /// "3 môn" cho ngày mai/ngày kia; hôm nay không có nhãn
    let countLabel: String?
    let rows: [ThreeDaysCardItemPayload]
    /// Tên môn được 2 dòng khi cột có tối đa 2 môn
    let nameLines: Int
    /// "+2 môn · đến 19h15"
    let moreLabel: String?
    /// "✓ Đã xong 6 môn" khi hôm nay đã học hết
    let doneLabel: String?
    let emptyText: String?
    let deepLink: String
    /// Hôm nay còn môn chưa học: "✓ N môn đã xong" (xanh lá) ngay dưới tiêu đề cột
    var pastLine: String? = nil
}

struct ThreeDays4x2ViewModel {
    let hasSnapshot: Bool
    let authMessage: String?
    let columns: [ThreeDaysColumnPayload]

    static func placeholder() -> ThreeDays4x2ViewModel {
        ThreeDays4x2ViewModel(
            hasSnapshot: false,
            authMessage: "Đăng nhập để xem lịch",
            columns: []
        )
    }
}

/// Tên App Group thật sau khi ký: SideStore/AltStore đổi tên group (vd. group.com.tramkien.hau.<TEAMID>).
/// Đọc từ embedded.mobileprovision; không có (bản App Store) thì dùng group gốc.
/// Giữ giống hệt bản trong Runner/AppDelegate.swift.
enum TramKienAppGroup {
    static let fallback = "group.vn.edu.hau.tramkien"
    static let id: String = {
        let url = Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String]
        else { return fallback }
        return groups.first(where: {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
        }) ?? fallback
    }()
}

func readSnapshotFromAppGroup() -> SnapshotPayload? {
    let appGroupId = TramKienAppGroup.id
    let maxAgeMs: Int64 = 180 * 24 * 60 * 60 * 1000
    let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

    // 1. Ưu tiên đọc trực tiếp chuỗi JSON từ UserDefaults (chuẩn HomeWidget)
    let sharedDefaults = UserDefaults(suiteName: appGroupId)
    // Chỉ nhận snapshot của tài khoản đang đăng nhập (app ghi khoá này lúc đăng nhập, xoá lúc đăng xuất)
    let activeOwner = sharedDefaults?.string(forKey: "widget_active_owner") ?? ""
    func ownedByActive(_ p: SnapshotPayload) -> Bool { !activeOwner.isEmpty && p.owner == activeOwner }
    let candidateKeys = [
        "widget_schedule_snapshot",
        "flutter.widget_schedule_snapshot"
    ]
    for key in candidateKeys {
        if let jsonStr = sharedDefaults?.string(forKey: key) ?? UserDefaults.standard.string(forKey: key),
           let data = jsonStr.data(using: .utf8),
           let payload = try? JSONDecoder().decode(SnapshotPayload.self, from: data),
           payload.version == 1, ownedByActive(payload) {
            if payload.generatedAt <= 0 || (nowMs - payload.generatedAt <= maxAgeMs) {
                return payload
            }
        }
    }

    // 2. Fallback đọc file vật lý từ Shared App Group Container
    if let containerUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId) {
        let fileUrl = containerUrl.appendingPathComponent("widget_schedule_snapshot.json")
        if let data = try? Data(contentsOf: fileUrl),
           let payload = try? JSONDecoder().decode(SnapshotPayload.self, from: data),
           payload.version == 1, ownedByActive(payload) {
            if payload.generatedAt <= 0 || (nowMs - payload.generatedAt <= maxAgeMs) {
                return payload
            }
        }
    }
    return nil
}

func truncatePreserveSuffixSwift(_ name: String, maxLength: Int) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.count <= maxLength { return trimmed }

    let pattern = "(\\s+(?:[0-9]+|[IVXLCDM]+|[A-Za-z]))$"
    if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
       let match = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: trimmed.utf16.count)) {
        if let suffixRange = Range(match.range(at: 1), in: trimmed) {
            let suffix = String(trimmed[suffixRange])
            let budget = maxLength - 1 - suffix.count
            if budget >= 6 {
                let leftBudget = Int(Double(budget) * 0.55)
                let rightBudget = budget - leftBudget
                let leftPart = String(trimmed.prefix(leftBudget)).trimmingCharacters(in: .whitespaces)
                let beforeSuffix = String(trimmed[..<suffixRange.lowerBound])
                let rightPart = String(beforeSuffix.suffix(rightBudget)).trimmingCharacters(in: .whitespaces)
                if !rightPart.isEmpty {
                    return "\(leftPart)…\(rightPart)\(suffix)"
                } else {
                    return "\(leftPart)…\(suffix)"
                }
            }
        }
    }
    let endIndex = trimmed.index(trimmed.startIndex, offsetBy: max(1, maxLength - 1))
    return "\(String(trimmed[..<endIndex]).trimmingCharacters(in: .whitespaces))…"
}

func evaluateToday2x2(snapshot: SnapshotPayload?, at date: Date) -> Today2x2ViewModel {
    var calendar = Calendar(identifier: .gregorian)
    if let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
        calendar.timeZone = tz
    }

    let timeFormatter = DateFormatter()
    timeFormatter.dateFormat = "HH:mm"
    timeFormatter.timeZone = calendar.timeZone

    let isoFormatter = DateFormatter()
    isoFormatter.dateFormat = "yyyy-MM-dd"
    isoFormatter.timeZone = calendar.timeZone

    let todayIso = isoFormatter.string(from: date)
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)

    guard let snapshot = snapshot, snapshot.version == 1 else {
        return Today2x2ViewModel(
            stateType: "noSnapshot",
            statusLabel: "",
            subjectName: "Đăng nhập để xem lịch",
            displayTitle: "Đăng nhập để xem lịch",
            subInfo: "",
            showProgressBar: false,
            progress: 0.0,
            countdownIos: nil,
            isExam: false,
            colorIndex: 0,
            endEstimated: false,
            deepLinkUrl: "tramkien://schedule?date=\(todayIso)"
        )
    }

    let sessions = snapshot.sessions

    func isSameDay(_ epochMs: Int64, targetDate: Date) -> Bool {
        let d = Date(timeIntervalSince1970: Double(epochMs) / 1000.0)
        return calendar.isDate(d, inSameDayAs: targetDate)
    }

    let todaySessions = sessions.filter { isSameDay($0.startMs, targetDate: date) }
    let tomorrowDate = calendar.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(86400)
    let tomorrowSessions = sessions.filter { isSameDay($0.startMs, targetDate: tomorrowDate) }

    // 1. Môn đang diễn ra (current)
    let activeSessions = todaySessions.filter { $0.startMs <= nowMs && nowMs < $0.endMs }
    var selectedSession: SnapshotSessionPayload? = nil
    var statusLabel = ""

    if !activeSessions.isEmpty {
        let sorted = activeSessions.sorted { a, b in
            if a.kind == "exam" && b.kind != "exam" { return true }
            if b.kind == "exam" && a.kind != "exam" { return false }
            return a.startMs < b.startMs
        }
        let active = sorted.first!
        selectedSession = active
        statusLabel = (active.kind == "exam") ? "Đang thi" : "Đang học"
    }

    // 2. Môn sắp tới gần nhất trong ngày (theo startMs, nếu trùng giờ thì ưu tiên môn thi)
    if selectedSession == nil {
        let upcomingSessions = todaySessions.filter { $0.startMs > nowMs }
            .sorted { a, b in
                if a.startMs != b.startMs { return a.startMs < b.startMs }
                if a.kind == "exam" && b.kind != "exam" { return true }
                if b.kind == "exam" && a.kind != "exam" { return false }
                return false
            }
        if let next = upcomingSessions.first {
            selectedSession = next
            statusLabel = (next.kind == "exam") ? "Lịch thi" : "Hôm nay"
        }
    }

    // 4. Hết ngày: Môn đầu tiên của ngày mai
    if selectedSession == nil && !tomorrowSessions.isEmpty {
        let sortedTomorrow = tomorrowSessions.sorted { $0.startMs < $1.startMs }
        selectedSession = sortedTomorrow.first
        statusLabel = "Ngày mai"
    }

    if let s = selectedSession {
        let isExam = s.kind == "exam"
        let isEndEstimated = s.endEstimated == true
        let isCurrent = (s.startMs <= nowMs && nowMs < s.endMs)

        let showProgress = isCurrent && !isEndEstimated
        let total = Double(s.endMs - s.startMs)
        let elapsed = Double(nowMs - s.startMs)
        let progress = total > 0 ? (elapsed / total) : 0.0

        let remainingMinutes = max(0, Int((s.endMs - nowMs) / 60000))
        let countdownIos = (isCurrent && !isEndEstimated) ? "Còn \(remainingMinutes) phút" : nil

        let startTimeDate = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
        let timeStr = timeFormatter.string(from: startTimeDate)
        let subInfo = s.room.trimmingCharacters(in: .whitespaces).isEmpty
            ? timeStr
            : "\(timeStr) · \(s.room.trimmingCharacters(in: .whitespaces))"

        let sessionDateIso = isoFormatter.string(from: startTimeDate)
        let deepLink = "tramkien://schedule?date=\(sessionDateIso)&sessionId=\(s.id)"

        // Tìm ca tiếp theo sau ca được chọn
        var nextLabel: String? = nil
        var nextSubject: String? = nil
        let afterSessions = todaySessions.filter { $0.startMs >= s.endMs && $0.id != s.id }
            .sorted { $0.startMs < $1.startMs }
        let deadlineMs = nowMs + 7 * 86400 * 1000
        let futureSessions = sessions.filter { $0.startMs > s.endMs && $0.startMs <= deadlineMs && $0.id != s.id }
            .sorted { $0.startMs < $1.startMs }

        var isNextExam = false
        if let next = afterSessions.first ?? futureSessions.first {
            isNextExam = (next.kind == "exam")
            let nextDate = Date(timeIntervalSince1970: Double(next.startMs) / 1000.0)
            let nextTimeStr = timeFormatter.string(from: nextDate)
            let isAfterToday = !calendar.isDate(nextDate, inSameDayAs: date)
            let isTomorrow = calendar.isDate(nextDate, inSameDayAs: tomorrowDate)
            if !isAfterToday {
                nextLabel = "TIẾP THEO · \(nextTimeStr)"
            } else if isTomorrow {
                nextLabel = "NGÀY MAI · \(nextTimeStr)"
            } else {
                let nWk = calendar.component(.weekday, from: nextDate)
                let nWkStr: String = {
                    switch nWk {
                    case 2: return "T2"
                    case 3: return "T3"
                    case 4: return "T4"
                    case 5: return "T5"
                    case 6: return "T6"
                    case 7: return "T7"
                    default: return "CN"
                    }
                }()
                nextLabel = "\(nWkStr) · \(nextTimeStr)"
            }
            let rawTitle = (next.short?.isEmpty == false) ? next.short! : next.subject
            let nextTitle = truncatePreserveSuffixSwift(rawTitle, maxLength: 22)
            let nextRoom = simplifyRoomSwift(next.room)
            let prefix = (isNextExam && !nextTitle.lowercased().hasPrefix("thi")) ? "Thi " : ""
            nextSubject = nextRoom.isEmpty ? "\(prefix)\(nextTitle)" : "\(prefix)\(nextTitle) · \(nextRoom)"
        }

        return Today2x2ViewModel(
            stateType: "sessionActive",
            statusLabel: statusLabel,
            subjectName: s.subject,
            displayTitle: truncatePreserveSuffixSwift(s.subject, maxLength: 40),
            subInfo: subInfo,
            showProgressBar: showProgress,
            progress: progress,
            countdownIos: countdownIos,
            isExam: isExam,
            colorIndex: s.color,
            endEstimated: isEndEstimated,
            deepLinkUrl: deepLink,
            nextSessionLabel: nextLabel,
            nextSessionSubject: nextSubject,
            isNextExam: isNextExam
        )
    }

    // 5. Trạng thái trống (Mục 3.6)
    let deadlineMs = nowMs + 7 * 86400 * 1000
    let futureSessions = sessions.filter { $0.startMs > nowMs && $0.startMs <= deadlineMs }
        .sorted { $0.startMs < $1.startMs }

    let nextPreviewText: String
    if let next = futureSessions.first {
        let nextDate = Date(timeIntervalSince1970: Double(next.startMs) / 1000.0)
        let weekdayNum = calendar.component(.weekday, from: nextDate)
        let weekdayStr: String
        switch weekdayNum {
        case 2: weekdayStr = "T2"
        case 3: weekdayStr = "T3"
        case 4: weekdayStr = "T4"
        case 5: weekdayStr = "T5"
        case 6: weekdayStr = "T6"
        case 7: weekdayStr = "T7"
        default: weekdayStr = "CN"
        }
        let timeStr = timeFormatter.string(from: nextDate)
        let nameStr = (next.short?.isEmpty == false) ? next.short! : next.subject
        nextPreviewText = "Tiếp theo: \(weekdayStr) \(timeStr) \(nameStr)"
    } else {
        nextPreviewText = "Không có lịch sắp tới"
    }

    let emptyTitle = todaySessions.isEmpty
        ? "Hôm nay không có lịch"
        : "Hôm nay đã xong \(todaySessions.count) môn"

    return Today2x2ViewModel(
        stateType: todaySessions.isEmpty ? "emptyDay" : "allFinished",
        statusLabel: "",
        subjectName: emptyTitle,
        displayTitle: emptyTitle,
        subInfo: nextPreviewText,
        showProgressBar: false,
        progress: 0.0,
        countdownIos: nil,
        isExam: false,
        colorIndex: 0,
        endEstimated: false,
        deepLinkUrl: "tramkien://schedule?date=\(todayIso)",
        nextSessionLabel: nil,
        nextSessionSubject: nil
    )
}

// MARK: - Tiện ích chung cho widget 3 Ngày / Tháng

private let widgetDayMs: Int64 = 86_400_000

/// Số môn khác nhau (một môn học cả sáng lẫn chiều vẫn tính 1 môn)
func widgetSubjectCount(_ sessions: [SnapshotSessionPayload]) -> Int {
    Set(sessions.map { $0.subject.trimmingCharacters(in: .whitespacesAndNewlines) }).count
}

/// Ưu tiên ca thi khi không đủ chỗ, rồi xếp lại theo giờ
func widgetPickVisible(_ sessions: [SnapshotSessionPayload], max limit: Int) -> [SnapshotSessionPayload] {
    let exams = Array(sessions.filter { $0.kind == "exam" }.prefix(limit))
    let classes = Array(sessions.filter { $0.kind != "exam" }.prefix(Swift.max(0, limit - exams.count)))
    return (exams + classes).sorted { $0.startMs < $1.startMs }
}

func widgetRowState(_ s: SnapshotSessionPayload, nowMs: Int64) -> WidgetRowState {
    if s.endMs <= nowMs { return .past }
    if s.startMs <= nowMs { return .now }
    return .next
}

/// "+2 môn · đến 19h15": số môn bị ẩn và giờ kết thúc lịch của ngày
func widgetMoreLabel(hidden: Int, dayEndMs: Int64) -> String? {
    guard hidden > 0 else { return nil }
    let end = WeeklyFormatters.time.string(from: Date(timeIntervalSince1970: Double(dayEndMs) / 1000.0))
    return "+\(hidden) môn · đến \(end.replacingOccurrences(of: ":", with: "h"))"
}

private func widgetWeekdayLabel(_ date: Date, calendar: Calendar) -> String {
    ["CN", "T2", "T3", "T4", "T5", "T6", "T7"][max(0, min(6, calendar.component(.weekday, from: date) - 1))]
}

private func widgetSessionsOfDay(_ sorted: [SnapshotSessionPayload], dayStartMs: Int64) -> [SnapshotSessionPayload] {
    sorted.filter { $0.startMs >= dayStartMs && $0.startMs < dayStartMs + widgetDayMs }
}

private func widgetDeepLink(_ s: SnapshotSessionPayload) -> String {
    let iso = WeeklyFormatters.iso.string(from: Date(timeIntervalSince1970: Double(s.startMs) / 1000.0))
    return "tramkien://schedule?date=\(iso)&sessionId=\(s.id)"
}

// MARK: - Tháng + Hôm nay (4x2)

func evaluateMonthToday4x2(snapshot: SnapshotPayload?, at date: Date, monthOffset: Int = 0) -> MonthToday4x2ViewModel {
    var calendar = Calendar(identifier: .gregorian)
    if let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
        calendar.timeZone = tz
    }

    let targetDate = calendar.date(byAdding: .month, value: monthOffset, to: date) ?? date
    let targetYear = calendar.component(.year, from: targetDate)
    let targetMonth = calendar.component(.month, from: targetDate)
    let monthTitle = "Tháng \(targetMonth)/\(targetYear)"

    let startOfMonth = calendar.date(from: DateComponents(year: targetYear, month: targetMonth, day: 1)) ?? targetDate
    let firstDayDow = calendar.component(.weekday, from: startOfMonth)
    let emptyLeading = (firstDayDow == 1) ? 6 : (firstDayDow - 2)
    let daysInMonth = calendar.range(of: .day, in: .month, for: startOfMonth)?.count ?? 30
    let weeks = Int(ceil(Double(emptyLeading + daysInMonth) / 7.0))

    let nowYear = calendar.component(.year, from: date)
    let nowMonth = calendar.component(.month, from: date)
    let nowDay = calendar.component(.day, from: date)

    // Đánh dấu ngày có học / có thi cho cả lưới (gồm ngày tháng trước/sau ở hàng đầu, hàng cuối)
    // bằng phép so sánh mili-giây (múi giờ VN không đổi giờ theo mùa)
    let monthStartMs = Int64(startOfMonth.timeIntervalSince1970 * 1000)
    let cellCount = weeks * 7
    let gridStartMs = monthStartMs - Int64(emptyLeading) * widgetDayMs
    var cellHasClass = Array(repeating: false, count: cellCount)
    var cellHasExam = Array(repeating: false, count: cellCount)
    if let snapshot = snapshot, snapshot.version == 1 {
        for s in snapshot.sessions where s.startMs >= gridStartMs && s.startMs < gridStartMs + Int64(cellCount) * widgetDayMs {
            let idx = Int((s.startMs - gridStartMs) / widgetDayMs)
            if s.kind == "exam" { cellHasExam[idx] = true } else { cellHasClass[idx] = true }
        }
    }

    var cells: [MonthGridDayPayload?] = []
    for idx in 0..<cellCount {
        let cellDate = calendar.date(byAdding: .day, value: idx - emptyLeading, to: startOfMonth) ?? startOfMonth
        let y = calendar.component(.year, from: cellDate)
        let m = calendar.component(.month, from: cellDate)
        let d = calendar.component(.day, from: cellDate)
        let dateIso = String(format: "%04d-%02d-%02d", y, m, d)
        cells.append(MonthGridDayPayload(
            dateIso: dateIso,
            day: d,
            month: m,
            year: y,
            isToday: y == nowYear && m == nowMonth && d == nowDay,
            hasClasses: cellHasClass[idx],
            hasExam: cellHasExam[idx],
            deepLink: "tramkien://schedule?date=\(dateIso)",
            isOtherMonth: m != targetMonth
        ))
    }

    let todayTitle = "Hôm nay \(WeeklyFormatters.dayMonth.string(from: date))"
    guard let snapshot = snapshot, snapshot.version == 1 else {
        return MonthToday4x2ViewModel(
            monthTitle: monthTitle, weekdayHeaders: ["T2", "T3", "T4", "T5", "T6", "T7", "CN"], cells: cells,
            todayTitle: todayTitle, todayCount: "", pastLine: nil, doneLine: nil, sectionLabel: nil,
            rows: [], moreLabel: nil, emptyText: "Đăng nhập để xem lịch"
        )
    }

    let nowMs = Int64(date.timeIntervalSince1970 * 1000)
    let todayStart = Int64(calendar.startOfDay(for: date).timeIntervalSince1970 * 1000)
    let sorted = snapshot.sessions.sorted { $0.startMs < $1.startMs }
    let today = widgetSessionsOfDay(sorted, dayStartMs: todayStart)
    let remaining = today.filter { $0.endMs > nowMs }
    let past = today.filter { $0.endMs <= nowMs }

    func row(_ s: SnapshotSessionPayload, full: Bool) -> MonthTodayCardItemPayload {
        MonthTodayCardItemPayload(
            id: s.id,
            timeStr: WeeklyFormatters.time.string(from: Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)),
            name: full
                ? truncatePreserveSuffixSwift(s.subject.trimmingCharacters(in: .whitespacesAndNewlines), maxLength: 48)
                : widgetAbbrName(s),
            roomStr: simplifyRoomSwift(s.room),
            isExam: s.kind == "exam",
            state: widgetRowState(s, nowMs: nowMs),
            colorIndex: s.color,
            deepLink: widgetDeepLink(s)
        )
    }

    var pastLine: String? = nil
    var doneLine: String? = nil
    var sectionLabel: String? = nil
    var rows: [MonthTodayCardItemPayload] = []
    var moreLabel: String? = nil
    var emptyText: String? = nil

    // Mỗi môn chiếm 2 hàng (giờ…phòng, tên). Widget iOS chứa được 7 hàng kể cả tiêu đề "Hôm nay":
    // tối đa 3 môn, phần dư dồn vào "+N môn · đến …".
    let lineBudget = 7
    if !remaining.isEmpty {
        if !past.isEmpty { pastLine = "✓ \(widgetSubjectCount(past)) môn đã xong" }
        let maxRows = widgetMonthRowLimit(count: remaining.count, fixedLines: 1 + (pastLine == nil ? 0 : 1), budget: lineBudget)
        let visible = remaining.count > maxRows ? widgetPickVisible(remaining, max: maxRows) : remaining
        moreLabel = widgetMoreLabel(hidden: remaining.count - visible.count, dayEndMs: remaining.last?.endMs ?? 0)
        // Hôm nay: luôn tên đầy đủ
        rows = visible.map { row($0, full: true) }
    } else {
        if !today.isEmpty { doneLine = "✓ Xong \(widgetSubjectCount(today)) môn hôm nay" }
        var found = false
        for offset in 1...7 {
            let dayStart = todayStart + Int64(offset) * widgetDayMs
            let list = widgetSessionsOfDay(sorted, dayStartMs: dayStart)
            guard !list.isEmpty else { continue }
            let dayDate = Date(timeIntervalSince1970: Double(dayStart) / 1000.0)
            let wk = widgetWeekdayLabel(dayDate, calendar: calendar)
            let ddmm = WeeklyFormatters.dayMonth.string(from: dayDate)
            sectionLabel = offset == 1 ? "Ngày mai · \(wk) \(ddmm)" : "\(wk) \(ddmm)"
            let maxRows = widgetMonthRowLimit(count: list.count, fixedLines: 2 + (doneLine == nil ? 0 : 1), budget: lineBudget)
            let visible = list.count > maxRows ? widgetPickVisible(list, max: maxRows) : list
            moreLabel = widgetMoreLabel(hidden: list.count - visible.count, dayEndMs: list.last?.endMs ?? 0)
            // Hôm nay đã học xong, hiện ngày kế tiếp: viết tắt toàn bộ
            rows = visible.map { row($0, full: false) }
            found = true
            break
        }
        if !found { emptyText = today.isEmpty ? "Không có lịch 7 ngày tới" : "Không có lịch sắp tới" }
    }
    let useFullNames = remaining.isEmpty == false

    return MonthToday4x2ViewModel(
        monthTitle: monthTitle,
        weekdayHeaders: ["T2", "T3", "T4", "T5", "T6", "T7", "CN"],
        cells: cells,
        todayTitle: todayTitle,
        todayCount: today.isEmpty ? "" : "\(widgetSubjectCount(today)) môn",
        pastLine: pastLine,
        doneLine: doneLine,
        sectionLabel: sectionLabel,
        rows: rows,
        moreLabel: moreLabel,
        emptyText: emptyText,
        nameLines: useFullNames ? 2 : 1
    )
}

/// Số môn tối đa của danh sách lịch tháng: mỗi môn 2 hàng, tối đa 3 môn, cộng 1 hàng "+N môn"
/// khi còn môn bị ẩn; [fixedLines] gồm tiêu đề và các dòng phụ, [budget] là số hàng widget chứa được.
func widgetMonthRowLimit(count n: Int, fixedLines: Int, budget: Int) -> Int {
    var r = min(3, n)
    while r > 1 {
        let more = n > r ? 1 : 0
        if fixedLines + more + 2 * r <= budget { return r }
        r -= 1
    }
    return max(1, r)
}

/// Tên viết tắt toàn bộ cho widget 3 ngày / Tháng khi ngày có > 2 môn
func widgetAbbrName(_ s: SnapshotSessionPayload) -> String {
    let a = (s.abbr ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return a.isEmpty ? lockShortNameForWidget(s) : a
}

/// Ngày có ≤ 2 môn (đếm số buổi của cả ngày) thì hiện tên đầy đủ, tối đa 2 dòng
func widgetUseFullNames(_ daySessions: [SnapshotSessionPayload]) -> Bool {
    daySessions.count <= 2
}

/// Tên viết tắt sinh từ app (logic không đổi); trống thì dùng tên môn
func lockShortNameForWidget(_ s: SnapshotSessionPayload) -> String {
    let short = (s.short ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return short.isEmpty ? s.subject.trimmingCharacters(in: .whitespacesAndNewlines) : short
}

func simplifyRoomSwift(_ rawRoom: String) -> String {
    var room = rawRoom.trimmingCharacters(in: .whitespacesAndNewlines)
    if room.isEmpty { return "" }
    if let parenRegex = try? NSRegularExpression(pattern: "\\(.*?\\)", options: []) {
        room = parenRegex.stringByReplacingMatches(in: room, range: NSRange(location: 0, length: room.utf16.count), withTemplate: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    if let pRegex = try? NSRegularExpression(pattern: "^[Pp]\\.([A-Za-z0-9]+)", options: []) {
        room = pRegex.stringByReplacingMatches(in: room, range: NSRange(location: 0, length: room.utf16.count), withTemplate: "P$1")
    }
    return room.trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - 3 Ngày (4x2): dòng thời gian

func evaluateThreeDays4x2(snapshot: SnapshotPayload?, at date: Date) -> ThreeDays4x2ViewModel {
    guard let snapshot = snapshot, snapshot.version == 1 else {
        return ThreeDays4x2ViewModel.placeholder()
    }

    var calendar = Calendar(identifier: .gregorian)
    if let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
        calendar.timeZone = tz
    }
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)
    let todayStart = Int64(calendar.startOfDay(for: date).timeIntervalSince1970 * 1000)
    let sorted = snapshot.sessions.sorted { $0.startMs < $1.startMs }
    let maxRows = 3

    var columns: [ThreeDaysColumnPayload] = []
    for colIdx in 0..<3 {
        let dayStart = todayStart + Int64(colIdx) * widgetDayMs
        let dayDate = Date(timeIntervalSince1970: Double(dayStart) / 1000.0)
        let isToday = colIdx == 0
        let ddmm = WeeklyFormatters.dayMonth.string(from: dayDate)
        let title = isToday ? "Hôm nay \(ddmm)" : "\(widgetWeekdayLabel(dayDate, calendar: calendar)) · \(ddmm)"
        let dateIso = WeeklyFormatters.iso.string(from: dayDate)
        let day = widgetSessionsOfDay(sorted, dayStartMs: dayStart)

        guard !day.isEmpty else {
            columns.append(ThreeDaysColumnPayload(
                dateIso: dateIso, title: title, isToday: isToday, countLabel: nil, rows: [], nameLines: 1,
                moreLabel: nil, doneLabel: nil, emptyText: "Không có lịch", deepLink: "tramkien://schedule?date=\(dateIso)"
            ))
            continue
        }

        let pool = isToday ? day.filter { $0.endMs > nowMs } : day
        let finishedToday = isToday && pool.isEmpty
        let visible = finishedToday ? Array(day.suffix(maxRows)) : widgetPickVisible(pool, max: maxRows)
        let fullNames = widgetUseFullNames(day)

        let rows = visible.map { s -> ThreeDaysCardItemPayload in
            let fullName = s.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = fullNames
                ? truncatePreserveSuffixSwift(fullName, maxLength: 48)
                : widgetAbbrName(s)
            return ThreeDaysCardItemPayload(
                id: s.id,
                timeStr: WeeklyFormatters.time.string(from: Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)),
                roomStr: simplifyRoomSwift(s.room),
                name: name,
                isExam: s.kind == "exam",
                state: widgetRowState(s, nowMs: nowMs),
                colorIndex: s.color,
                deepLink: widgetDeepLink(s)
            )
        }

        columns.append(ThreeDaysColumnPayload(
            dateIso: dateIso,
            title: title,
            isToday: isToday,
            countLabel: isToday ? nil : "\(widgetSubjectCount(day)) môn",
            rows: rows,
            nameLines: fullNames ? 2 : 1,
            moreLabel: finishedToday ? nil : widgetMoreLabel(hidden: pool.count - visible.count, dayEndMs: pool.last?.endMs ?? 0),
            doneLabel: finishedToday ? "✓ Đã xong \(widgetSubjectCount(day)) môn" : nil,
            emptyText: nil,
            deepLink: "tramkien://schedule?date=\(dateIso)",
            pastLine: (isToday && !finishedToday && pool.count < day.count)
                ? "✓ \(widgetSubjectCount(day.filter { $0.endMs <= nowMs })) môn đã xong" : nil
        ))
    }

    return ThreeDays4x2ViewModel(hasSnapshot: true, authMessage: nil, columns: columns)
}

// MARK: - Weekly (4x4) Models (SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Bước 5)

struct WeeklyDayStripPayload {
    let weekday: String
    let dateText: String
    let countText: String
    let count: Int
    let isToday: Bool
    let isPastDay: Bool
    /// Chạm vào ngày ở dải T2…CN mở app đúng ngày đó
    var dateIso: String = ""
}

struct WeeklySessionRowPayload: Identifiable {
    let id: Int
    let timeStr: String
    let displayTitle: String
    let roomStr: String
    let isExam: Bool
    let isPast: Bool
    let isToday: Bool
    let colorIndex: Int
    let deepLink: String
    /// Đang học/thi: chấm timeline đặc màu nhấn
    var isNow: Bool = false
}

struct WeeklyDayGroupPayload: Identifiable {
    let id: String
    let headerTitle: String
    let isToday: Bool
    let isPastDay: Bool
    let sessions: [WeeklySessionRowPayload]
}

struct WeeklyMergedEmptyPayload: Identifiable {
    let id: String
    let displayTitle: String
}

enum WeeklyScheduleListItemPayload: Identifiable {
    case header(WeeklyDayGroupPayload)
    case session(WeeklySessionRowPayload)
    case emptyDays(WeeklyMergedEmptyPayload)

    var id: String {
        switch self {
        case .header(let g): return "header_\(g.id)"
        case .session(let s): return "session_\(s.id)"
        case .emptyDays(let e): return "empty_\(e.id)"
        }
    }
}

struct Weekly4x4ViewModel {
    let hasSnapshot: Bool
    let authMessage: String?
    let title: String
    let daysStrip: [WeeklyDayStripPayload]
    let items: [WeeklyScheduleListItemPayload]
    let footerText: String?
    let weekendFooterText: String?
    let totalSessions: Int
    /// Phân trang (iOS không cho widget cuộn): trang đang hiện, tổng số trang, trang mặc định (có tiết sắp tới)
    var pageIndex: Int = 0
    var pageCount: Int = 1
    var defaultPageIndex: Int = 0
    /// Trang chứa từng ngày T2…CN (-1 = không có): chạm ngày ở dải trên để chuyển tới trang đó
    var dayPage: [Int] = []

    var isAdaptive: Bool {
        return true
    }

    static func placeholder() -> Weekly4x4ViewModel {
        let weekdayLabels = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]
        let strip = weekdayLabels.map {
            WeeklyDayStripPayload(weekday: $0, dateText: "--/--", countText: "\u{00B7}", count: 0, isToday: false, isPastDay: false)
        }
        return Weekly4x4ViewModel(
            hasSnapshot: false,
            authMessage: "Đăng nhập để xem lịch",
            title: "Tuần",
            daysStrip: strip,
            items: [],
            footerText: nil,
            weekendFooterText: nil,
            totalSessions: 0
        )
    }
}

/// DateFormatter tạo một lần (tạo mới mỗi lần tính ở từng mốc timeline rất tốn).
enum WeeklyFormatters {
    private static func make(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        return formatter
    }
    static let dayMonth = make("dd/MM")
    static let time = make("HH:mm")
    static let iso = make("yyyy-MM-dd")
}

func evaluateWeekly4x4(snapshot: SnapshotPayload?, at date: Date, weekOffset: Int = 0, pageOffset: Int = 0) -> Weekly4x4ViewModel {
    var vnCalendar = Calendar(identifier: .gregorian)
    if let vnTz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
        vnCalendar.timeZone = vnTz
    }

    let weekdayLabels = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)

    let dayMonthFormatter = WeeklyFormatters.dayMonth
    let timeFormatter = WeeklyFormatters.time
    let isoFormatter = WeeklyFormatters.iso

    let todayComponents = vnCalendar.dateComponents([.year, .month, .day, .weekday], from: date)
    let currentWeekday = todayComponents.weekday ?? 2
    let daysFromMonday = (currentWeekday == 1) ? 6 : (currentWeekday - 2)

    guard let todayStart = vnCalendar.date(from: DateComponents(year: todayComponents.year, month: todayComponents.month, day: todayComponents.day)),
          let currentMonday = vnCalendar.date(byAdding: .day, value: -daysFromMonday, to: todayStart),
          let targetMonday = vnCalendar.date(byAdding: .day, value: weekOffset * 7, to: currentMonday),
          let targetSunday = vnCalendar.date(byAdding: .day, value: 6, to: targetMonday) else {
        return Weekly4x4ViewModel.placeholder()
    }

    let startOfTodayMs = Int64(todayStart.timeIntervalSince1970 * 1000)
    let weekTitle = "Tuần \(dayMonthFormatter.string(from: targetMonday)) \u{2013} \(dayMonthFormatter.string(from: targetSunday))"

    guard let snapshot = snapshot, snapshot.version == 1 else {
        let strip = (0..<7).map { i -> WeeklyDayStripPayload in
            let d = vnCalendar.date(byAdding: .day, value: i, to: targetMonday) ?? targetMonday
            let comp = vnCalendar.dateComponents([.year, .month, .day], from: d)
            let isToday = (comp.year == todayComponents.year && comp.month == todayComponents.month && comp.day == todayComponents.day)
            let dTimeMs = Int64(d.timeIntervalSince1970 * 1000)
            return WeeklyDayStripPayload(
                weekday: weekdayLabels[i],
                dateText: dayMonthFormatter.string(from: d),
                countText: "\u{00B7}",
                count: 0,
                isToday: isToday,
                isPastDay: dTimeMs < startOfTodayMs
            )
        }
        return Weekly4x4ViewModel(
            hasSnapshot: false,
            authMessage: "Đăng nhập để xem lịch",
            title: weekTitle,
            daysStrip: strip,
            items: [],
            footerText: nil,
            weekendFooterText: nil,
            totalSessions: 0
        )
    }

    // Chia tiết theo ngày bằng phép so sánh mili-giây: múi giờ VN không có giờ mùa hè nên mỗi ngày
    // đúng 86.400.000 ms tính từ 0h thứ Hai. Trước đây mỗi tiết của cả học kỳ phải tính lịch tới 7 lần
    // ở mọi mốc timeline, làm thêm widget và chuyển trang chậm.
    var sessionsByDay: [[SnapshotSessionPayload]] = Array(repeating: [], count: 7)
    let weekStartMs = Int64(targetMonday.timeIntervalSince1970 * 1000)
    let dayMs: Int64 = 86_400_000
    for s in snapshot.sessions where s.startMs >= weekStartMs && s.startMs < weekStartMs + 7 * dayMs {
        sessionsByDay[Int((s.startMs - weekStartMs) / dayMs)].append(s)
    }

    for i in 0..<7 {
        sessionsByDay[i].sort { $0.startMs < $1.startMs }
    }

    var totalSessions = 0
    var strip: [WeeklyDayStripPayload] = []

    for i in 0..<7 {
        let count = sessionsByDay[i].count
        totalSessions += count
        let d = vnCalendar.date(byAdding: .day, value: i, to: targetMonday) ?? targetMonday
        let comp = vnCalendar.dateComponents([.year, .month, .day], from: d)
        let isToday = (comp.year == todayComponents.year && comp.month == todayComponents.month && comp.day == todayComponents.day)
        let dTimeMs = Int64(d.timeIntervalSince1970 * 1000)

        strip.append(WeeklyDayStripPayload(
            weekday: weekdayLabels[i],
            dateText: dayMonthFormatter.string(from: d),
            countText: count > 0 ? "\(count)" : "\u{00B7}",
            count: count,
            isToday: isToday,
            isPastDay: dTimeMs < startOfTodayMs,
            dateIso: isoFormatter.string(from: d)
        ))
    }

    // Danh sách đầy đủ cả tuần (tiêu đề ngày, tiết, các ngày trống gộp lại), rồi chia trang
    // theo chiều cao widget lớn. Trước đây chỉ lấy 8 tiết đầu theo thứ tự ngày nên tiết đã qua
    // đầu tuần chiếm chỗ, hôm nay bị ẩn, và nội dung tràn làm mất dải ngày phía trên.
    var allItems: [WeeklyScheduleListItemPayload] = []
    var itemDays: [Int] = []
    var dayHeaders: [Int: WeeklyDayGroupPayload] = [:]
    var emptyStart = -1
    var dayFirstItem = Array(repeating: -1, count: 7)

    func flushEmpty(_ currentIdx: Int) {
        if emptyStart != -1 {
            let startIdx = emptyStart
            let endIdx = currentIdx - 1
            for d in startIdx...endIdx { dayFirstItem[d] = allItems.count }
            let startWk = weekdayLabels[startIdx]
            let endWk = weekdayLabels[endIdx]
            let title = (startIdx == endIdx) ? "\(startWk): Không có lịch" : "\(startWk) \u{2013} \(endWk): Không có lịch"
            allItems.append(.emptyDays(WeeklyMergedEmptyPayload(id: "\(startIdx)_\(endIdx)", displayTitle: title)))
            itemDays.append(endIdx)
            emptyStart = -1
        }
    }

    for i in 0..<7 {
        let daySessions = sessionsByDay[i]
        if daySessions.isEmpty {
            if emptyStart == -1 {
                emptyStart = i
            }
            continue
        }
        flushEmpty(i)

        let d = vnCalendar.date(byAdding: .day, value: i, to: targetMonday) ?? targetMonday
        let comp = vnCalendar.dateComponents([.year, .month, .day], from: d)
        let isToday = (comp.year == todayComponents.year && comp.month == todayComponents.month && comp.day == todayComponents.day)
        let dTimeMs = Int64(d.timeIntervalSince1970 * 1000)
        let isPastDay = dTimeMs < startOfTodayMs
        let wkStr = weekdayLabels[i]
        let dateStr = dayMonthFormatter.string(from: d)
        let dateIso = isoFormatter.string(from: d)
        let headerTitle = isToday ? "Hôm nay \u{00B7} \(wkStr) \(dateStr)" : "\(wkStr) \(dateStr)"

        let rowPayloads = daySessions.map { s -> WeeklySessionRowPayload in
            let isExam = (s.kind == "exam")
            let sDate = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
            let rawTitle = s.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            return WeeklySessionRowPayload(
                id: s.id,
                timeStr: timeFormatter.string(from: sDate),
                displayTitle: isExam ? "Thi \(rawTitle)" : rawTitle,
                roomStr: simplifyRoomSwift(s.room),
                isExam: isExam,
                isPast: s.endMs <= nowMs,
                isToday: isToday,
                colorIndex: s.color,
                deepLink: "tramkien://schedule?date=\(dateIso)&sessionId=\(s.id)",
                isNow: s.startMs <= nowMs && nowMs < s.endMs
            )
        }

        let groupPayload = WeeklyDayGroupPayload(
            id: dateIso,
            headerTitle: headerTitle,
            isToday: isToday,
            isPastDay: isPastDay,
            sessions: rowPayloads
        )
        dayHeaders[i] = groupPayload
        dayFirstItem[i] = allItems.count
        allItems.append(.header(groupPayload))
        itemDays.append(i)
        for row in rowPayloads {
            allItems.append(.session(row))
            itemDays.append(i)
        }
    }
    flushEmpty(7)

    // Chiều cao (pt) từng dòng theo Weekly4x4SwiftUIView (adaptive): tiêu đề 15 + 8 đệm + 4 giãn,
    // tiết/ngày trống 28 + 4 giãn. Ngân sách = phần còn lại của widget lớn (~354pt) sau đệm,
    // tiêu đề tuần, dải 7 ngày và hàng nút ◀ ▶.
    func itemCost(_ item: WeeklyScheduleListItemPayload) -> Int {
        if case .header = item { return 27 }
        return 32
    }
    let pageBudget = 236

    func isUpcomingSession(_ item: WeeklyScheduleListItemPayload) -> Bool {
        if case .session(let s) = item { return !s.isPast }
        return false
    }
    func isSession(_ item: WeeklyScheduleListItemPayload) -> Bool {
        if case .session = item { return true }
        return false
    }

    // Mốc "hôm nay + giờ hiện tại" (chỉ tuần hiện tại): môn đầu tiên hôm nay chưa kết thúc,
    // hôm nay học xong thì môn cuối của hôm nay, không có lịch thì dòng từ hôm nay trở đi.
    // Trang mặc định bắt đầu đúng tại mốc; các môn trước đó nằm ở trang trước (◀).
    var anchorIdx: Int? = nil
    if weekOffset == 0, !allItems.isEmpty {
        let todayIdx = daysFromMonday
        anchorIdx = allItems.indices.first(where: { itemDays[$0] == todayIdx && isUpcomingSession(allItems[$0]) })
            ?? allItems.indices.last(where: { itemDays[$0] == todayIdx && isSession(allItems[$0]) })
            ?? allItems.indices.first(where: { itemDays[$0] >= todayIdx })
        // Môn mốc là môn đầu của ngày: lấy luôn tiêu đề ngày
        if let a = anchorIdx, a > 0, case .header = allItems[a - 1], itemDays[a - 1] == itemDays[a] {
            anchorIdx = a - 1
        }
    }

    var pages: [[WeeklyScheduleListItemPayload]] = []
    var pageFirstItemIndex: [Int] = []
    var current: [WeeklyScheduleListItemPayload] = []
    var used = 0
    for (idx, item) in allItems.enumerated() {
        let cost = itemCost(item)
        if !current.isEmpty && (idx == anchorIdx || used + cost > pageBudget) {
            pages.append(current)
            current = []
            used = 0
        }
        if current.isEmpty {
            pageFirstItemIndex.append(idx)
            // Sang trang giữa chừng một ngày: lặp lại tiêu đề ngày đó
            if case .session = item, let header = dayHeaders[itemDays[idx]] {
                current.append(.header(header))
                used += itemCost(.header(header))
            }
        }
        current.append(item)
        used += cost
    }
    if !current.isEmpty {
        pages.append(current)
    }
    if pages.isEmpty {
        pages = [[]]
        pageFirstItemIndex = [0]
    }

    // Trang mặc định chứa "hôm nay": ưu tiên tiết hôm nay chưa kết thúc, rồi tới tiêu đề hôm nay
    // (đã học xong vẫn ở trang hôm nay), rồi dòng ngày trống/ngày gần nhất từ hôm nay trở đi.
    // Tuần khác tuần hiện tại: trang có tiết chưa kết thúc đầu tiên, không có thì trang cuối.
    func pageOf(_ itemIndex: Int) -> Int {
        pageFirstItemIndex.lastIndex(where: { $0 <= itemIndex }) ?? 0
    }
    var defaultPage = pages.count - 1
    if let a = anchorIdx {
        defaultPage = pageOf(a)
    } else if let i = allItems.firstIndex(where: isUpcomingSession) {
        defaultPage = pageOf(i)
    }
    let pageIndex = min(max(defaultPage + pageOffset, 0), pages.count - 1)
    let dayPage = dayFirstItem.map { $0 < 0 ? -1 : pageOf($0) }

    return Weekly4x4ViewModel(
        hasSnapshot: true,
        authMessage: nil,
        title: weekTitle,
        daysStrip: strip,
        items: pages[pageIndex],
        footerText: nil,
        weekendFooterText: nil,
        totalSessions: totalSessions,
        pageIndex: pageIndex,
        pageCount: pages.count,
        defaultPageIndex: defaultPage,
        dayPage: dayPage
    )
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Bước 6: Lock Screen Models

/// Biểu tượng màn hình khoá: sách = học, bảng kẹp + bút = thi
enum LockIcon {
    case none, book, exam

    var systemName: String? {
        switch self {
        case .none: return nil
        case .book: return "book.fill"
        case .exam:
            if #available(iOSApplicationExtension 17.0, iOS 17.0, *) { return "pencil.and.list.clipboard" }
            return "pencil"
        }
    }
}

struct LockScreenRectangularViewModel {
    let line1: String
    let line2: String
    let line3: String?
    let isExam: Bool
    let endEstimated: Bool
    let deepLinkUrl: String
    var icon: LockIcon = .none

    static func placeholder() -> LockScreenRectangularViewModel {
        LockScreenRectangularViewModel(
            line1: "Đăng nhập để xem lịch",
            line2: "",
            line3: nil,
            isExam: false,
            endEstimated: false,
            deepLinkUrl: "tramkien://schedule"
        )
    }
}

struct LockScreenCircularViewModel {
    let centerText: String
    let progress: Double
    let hasActiveSession: Bool
    let deepLinkUrl: String
    /// Bố cục mới: biểu tượng + giờ / tên viết tắt / "còn 140p" · "sau 25p" · "Ngày mai"
    var topTime: String = ""
    var name: String = ""
    var bottom: String = ""
    var icon: LockIcon = .none

    static func placeholder() -> LockScreenCircularViewModel {
        LockScreenCircularViewModel(
            centerText: "--:--",
            progress: 0.0,
            hasActiveSession: false,
            deepLinkUrl: "tramkien://schedule"
        )
    }
}

struct LockScreenInlineViewModel {
    let text: String
    let deepLinkUrl: String
    var icon: LockIcon = .none

    static func placeholder() -> LockScreenInlineViewModel {
        LockScreenInlineViewModel(
            text: "Đăng nhập để xem lịch",
            deepLinkUrl: "tramkien://schedule"
        )
    }
}

// MARK: - Lock Screen: trạng thái chung cho widget tròn / chữ nhật / một dòng
// Đang học/thi: chỉ môn hiện tại (không báo môn kế). Giờ trống: môn kế trong ngày. Học xong: ngày học tiếp theo.

private struct LockScreenState {
    enum Kind { case current, upcoming, nextDay, none }
    let kind: Kind
    let session: SnapshotSessionPayload?
    let dayLabel: String
    let minutes: Int
    let progress: Double
    let nextDaySubjectCount: Int
}

/// "45p", "2h", "2h20m"
func lockDurationText(_ minutes: Int) -> String {
    if minutes < 60 { return "\(minutes)p" }
    let rest = minutes % 60
    return rest == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h\(String(format: "%02d", rest))m"
}

private func lockClock(_ ms: Int64) -> String {
    WeeklyFormatters.time.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
}

private func lockHour(_ ms: Int64) -> String {
    lockClock(ms).replacingOccurrences(of: ":", with: "h")
}

private func lockShortName(_ s: SnapshotSessionPayload) -> String {
    let short = (s.short ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return short.isEmpty ? s.subject.trimmingCharacters(in: .whitespacesAndNewlines) : short
}

private func lockRoomSeat(_ s: SnapshotSessionPayload) -> String {
    let room = s.room.trimmingCharacters(in: .whitespacesAndNewlines)
    var parts: [String] = []
    if !room.isEmpty { parts.append("Phòng \(room)") }
    if s.kind == "exam", let seat = s.seat?.trimmingCharacters(in: .whitespacesAndNewlines), !seat.isEmpty {
        parts.append("SBD \(seat)")
    }
    return parts.joined(separator: " · ")
}

private func lockScreenState(snapshot: SnapshotPayload?, at date: Date) -> LockScreenState? {
    guard let snapshot = snapshot, snapshot.version == 1 else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    if let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") { calendar.timeZone = tz }
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)
    let dayMs: Int64 = 86_400_000
    let todayStart = Int64(calendar.startOfDay(for: date).timeIntervalSince1970 * 1000)
    let sorted = snapshot.sessions.sorted { $0.startMs < $1.startMs }
    let today = sorted.filter { $0.startMs >= todayStart && $0.startMs < todayStart + dayMs }

    if let cur = today
        .filter({ $0.startMs <= nowMs && nowMs < $0.endMs })
        .sorted(by: { ($0.kind == "exam" ? 0 : 1, $0.startMs) < ($1.kind == "exam" ? 0 : 1, $1.startMs) })
        .first {
        let total = Double(max(1, cur.endMs - cur.startMs))
        return LockScreenState(kind: .current, session: cur, dayLabel: "",
                               minutes: Int((cur.endMs - nowMs + 59_999) / 60_000),
                               progress: min(1, max(0, Double(nowMs - cur.startMs) / total)),
                               nextDaySubjectCount: 0)
    }
    if let up = today.first(where: { $0.startMs > nowMs }) {
        return LockScreenState(kind: .upcoming, session: up, dayLabel: "",
                               minutes: Int((up.startMs - nowMs + 59_999) / 60_000),
                               progress: 0, nextDaySubjectCount: 0)
    }
    for offset in 1...7 {
        let start = todayStart + Int64(offset) * dayMs
        let list = sorted.filter { $0.startMs >= start && $0.startMs < start + dayMs }
        guard let first = list.first else { continue }
        let label: String
        if offset == 1 {
            label = "Ngày mai"
        } else {
            let weekday = calendar.component(.weekday, from: Date(timeIntervalSince1970: Double(start) / 1000.0))
            label = ["CN", "T2", "T3", "T4", "T5", "T6", "T7"][max(0, min(6, weekday - 1))]
        }
        return LockScreenState(kind: .nextDay, session: first, dayLabel: label, minutes: 0, progress: 0,
                               nextDaySubjectCount: Set(list.map { $0.subject }).count)
    }
    return LockScreenState(kind: .none, session: nil, dayLabel: "", minutes: 0, progress: 0, nextDaySubjectCount: 0)
}

private func lockDeepLink(_ s: SnapshotSessionPayload?) -> String {
    guard let s = s else { return "tramkien://schedule" }
    let iso = WeeklyFormatters.iso.string(from: Date(timeIntervalSince1970: Double(s.startMs) / 1000.0))
    return "tramkien://schedule?date=\(iso)&sessionId=\(s.id)"
}

func evaluateLockScreenRectangular(snapshot: SnapshotPayload?, at date: Date) -> LockScreenRectangularViewModel {
    guard let state = lockScreenState(snapshot: snapshot, at: date) else { return .placeholder() }
    guard let s = state.session else {
        return LockScreenRectangularViewModel(line1: "Hết lịch tuần này", line2: "", line3: nil,
                                              isExam: false, endEstimated: false, deepLinkUrl: "tramkien://schedule")
    }
    let isExam = s.kind == "exam"
    let roomSeat = lockRoomSeat(s)
    let line1: String
    var line3Parts: [String] = roomSeat.isEmpty ? [] : [roomSeat]
    switch state.kind {
    case .current:
        line1 = "\(isExam ? "Đang thi" : "Đang học") · còn \(lockDurationText(state.minutes))"
        if !isExam { line3Parts.append("đến \(lockHour(s.endMs))") }
    case .upcoming:
        line1 = "\(isExam ? "Sắp thi" : "Sắp tới") · sau \(lockDurationText(state.minutes))"
        line3Parts.append("bắt đầu \(lockHour(s.startMs))")
    default:
        line1 = "\(state.dayLabel)\(isExam ? " · Thi" : "") · \(lockClock(s.startMs))"
        if state.nextDaySubjectCount > 1 { line3Parts.append("\(state.nextDaySubjectCount) môn") }
    }
    var model = LockScreenRectangularViewModel(
        line1: line1,
        line2: s.subject.trimmingCharacters(in: .whitespacesAndNewlines),
        line3: line3Parts.isEmpty ? nil : line3Parts.joined(separator: " · "),
        isExam: isExam,
        endEstimated: s.endEstimated == true,
        deepLinkUrl: lockDeepLink(s)
    )
    model.icon = isExam ? .exam : .book
    return model
}

func evaluateLockScreenCircular(snapshot: SnapshotPayload?, at date: Date) -> LockScreenCircularViewModel {
    guard let state = lockScreenState(snapshot: snapshot, at: date) else { return .placeholder() }
    guard let s = state.session else {
        var model = LockScreenCircularViewModel(centerText: "Hết lịch", progress: 0, hasActiveSession: false,
                                                deepLinkUrl: "tramkien://schedule")
        model.name = "Hết lịch"
        return model
    }
    let bottom: String
    switch state.kind {
    case .current: bottom = "còn \(state.minutes)p"
    case .upcoming: bottom = "sau \(state.minutes)p"
    default: bottom = state.dayLabel
    }
    let name = lockShortName(s)
    var model = LockScreenCircularViewModel(centerText: name, progress: state.progress,
                                            hasActiveSession: state.kind == .current,
                                            deepLinkUrl: lockDeepLink(s))
    model.topTime = lockClock(s.startMs)
    model.name = name
    model.bottom = bottom
    model.icon = s.kind == "exam" ? .exam : .book
    return model
}

func evaluateLockScreenInline(snapshot: SnapshotPayload?, at date: Date) -> LockScreenInlineViewModel {
    guard let state = lockScreenState(snapshot: snapshot, at: date) else { return .placeholder() }
    guard let s = state.session else {
        return LockScreenInlineViewModel(text: "Hết lịch tuần này", deepLinkUrl: "tramkien://schedule")
    }
    let name = lockShortName(s)
    let room = s.room.trimmingCharacters(in: .whitespacesAndNewlines)
    let roomPart = room.isEmpty ? "" : " · \(room)"
    let text: String
    switch state.kind {
    case .current: text = "\(name)\(roomPart) · đến \(lockHour(s.endMs))"
    case .upcoming: text = "\(lockClock(s.startMs)) \(name)\(roomPart)"
    default: text = "\(state.dayLabel) \(lockClock(s.startMs)) \(name)\(roomPart)"
    }
    var model = LockScreenInlineViewModel(text: text, deepLinkUrl: lockDeepLink(s))
    model.icon = s.kind == "exam" ? .exam : .book
    return model
}

// MARK: - Timeline Entry

struct ScheduleWidgetEntry: TimelineEntry {
    let date: Date
    let title: String
    let subtitle: String
    let dayLabel: String
    let weekdayStr: String
    let dateStr: String
    let courseName: String
    let classCode: String // e.g. TH4327_23CN 2
    let timeSlot: String
    let room: String
    let showTeacher: Bool
    let showClassCode: Bool
    let isGlass: Bool
    let bgColorHex: String
    let bgOpacity: Double
    let accentColorHex: String
    let primaryColorHex: String
    let secondaryColorHex: String
    let days: [DaySchedulePayload]
    let todayClasses: [ClassItemPayload]
    let isLoggedIn: Bool
    let today2x2: Today2x2ViewModel
    let monthToday4x2: MonthToday4x2ViewModel
    let threeDays4x2: ThreeDays4x2ViewModel
    let weekly4x4: Weekly4x4ViewModel
    let lockScreenRectangular: LockScreenRectangularViewModel
    let lockScreenCircular: LockScreenCircularViewModel
    let lockScreenInline: LockScreenInlineViewModel
    let layoutMode: String
}


// MARK: - Timeline Provider Reading UserDefaults(suiteName: "group.vn.edu.hau.tramkien")

/// Loại widget trong bundle: mỗi widget chỉ tính đúng view model nó hiển thị.
enum WidgetVariant {
    case today, month, threeDays, week, lock, legacy
}

struct ScheduleTimelineProvider: TimelineProvider {
    typealias Entry = ScheduleWidgetEntry

    var variant: WidgetVariant = .legacy

    func placeholder(in context: Context) -> ScheduleWidgetEntry {
        ScheduleTimelineProvider.buildEntry(
            snapshot: ScheduleTimelineProvider.sampleSnapshot(), at: Date(),
            variant: variant, family: context.family, weeklyPageOffset: 0
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ScheduleWidgetEntry) -> Void) {
        let now = Date()
        if let snapshot = readSnapshotFromAppGroup() {
            // Đã có lịch thật (cả khi xem trước trong danh sách widget)
            completion(ScheduleTimelineProvider.buildEntry(
                snapshot: snapshot, at: now, variant: variant, family: context.family,
                weeklyPageOffset: WeeklyPageState.offset(at: now)
            ))
        } else if context.isPreview {
            // Chưa đăng nhập: xem trước bằng lịch mẫu thay vì "Đăng nhập để xem lịch"
            completion(placeholder(in: context))
        } else {
            completion(ScheduleTimelineProvider.loadData(for: context.family))
        }
    }

    /// Tạo entry từ snapshot, chỉ tính view model mà widget (variant/family) này dùng.
    static func buildEntry(snapshot: SnapshotPayload, at d: Date, variant: WidgetVariant,
                           family: WidgetFamily, weeklyPageOffset: Int) -> ScheduleWidgetEntry {
        let needsToday = family == .systemSmall
        let needsMonth = family == .systemMedium && (variant == .month || variant == .legacy)
        let needsThreeDays = family == .systemMedium && variant != .month
        let needsWeek = family == .systemLarge

        let t2x2 = needsToday ? evaluateToday2x2(snapshot: snapshot, at: d) : Today2x2ViewModel.placeholder()
        let m4x2 = needsMonth ? evaluateMonthToday4x2(snapshot: snapshot, at: d) : MonthToday4x2ViewModel.placeholder()
        let t3d = needsThreeDays ? evaluateThreeDays4x2(snapshot: snapshot, at: d) : ThreeDays4x2ViewModel.placeholder()
        let w4x4 = needsWeek ? evaluateWeekly4x4(snapshot: snapshot, at: d, pageOffset: weeklyPageOffset) : Weekly4x4ViewModel.placeholder()
        let lRect = family == .accessoryRectangular ? evaluateLockScreenRectangular(snapshot: snapshot, at: d) : LockScreenRectangularViewModel.placeholder()
        let lCirc = family == .accessoryCircular ? evaluateLockScreenCircular(snapshot: snapshot, at: d) : LockScreenCircularViewModel.placeholder()
        let lInln = family == .accessoryInline ? evaluateLockScreenInline(snapshot: snapshot, at: d) : LockScreenInlineViewModel.placeholder()

        return ScheduleWidgetEntry(
            date: d,
            title: "LỊCH HÔM NAY",
            subtitle: "",
            dayLabel: "HÔM NAY",
            weekdayStr: "",
            dateStr: "",
            courseName: t2x2.subjectName,
            classCode: "",
            timeSlot: "",
            room: "",
            showTeacher: false,
            showClassCode: false,
            isGlass: false,
            bgColorHex: "#FFFFFF",
            bgOpacity: 1.0,
            accentColorHex: "#185FA5",
            primaryColorHex: "#1F1F1E",
            secondaryColorHex: "#5F5E5A",
            days: [],
            todayClasses: [],
            isLoggedIn: true,
            today2x2: t2x2,
            monthToday4x2: m4x2,
            threeDays4x2: t3d,
            weekly4x4: w4x4,
            lockScreenRectangular: lRect,
            lockScreenCircular: lCirc,
            lockScreenInline: lInln,
            layoutMode: variant == .month ? "month_today" : "three_days"
        )
    }

    /// Lịch mẫu cho bản xem trước khi chưa có dữ liệu thật.
    static func sampleSnapshot(now: Date = Date()) -> SnapshotPayload {
        var cal = Calendar(identifier: .gregorian)
        if let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") { cal.timeZone = tz }
        let today = cal.startOfDay(for: now)
        func ms(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1000) }
        func at(_ day: Int, _ hour: Int, _ minute: Int) -> Int64 {
            ms(cal.date(byAdding: DateComponents(day: day, hour: hour, minute: minute), to: today) ?? today)
        }
        func session(_ id: Int, _ kind: String, _ subject: String, _ short: String,
                     _ start: Int64, _ minutes: Int64, _ room: String, _ color: Int) -> SnapshotSessionPayload {
            SnapshotSessionPayload(id: id, kind: kind, subject: subject, short: short, startMs: start,
                                   endMs: start + minutes * 60_000, room: room, teacher: nil, seat: nil,
                                   color: color, endEstimated: false)
        }
        let nowMs = ms(now)
        let sessions = [
            session(1, "class", "Lập trình thiết bị di động", "LTTBDĐ", nowMs - 30 * 60_000, 145, "H-H0302", 0),
            session(2, "class", "Cơ sở dữ liệu", "CSDL", nowMs + 150 * 60_000, 145, "M-M0403", 1),
            session(3, "class", "Trí tuệ nhân tạo", "AI", at(1, 6, 55), 145, "M-M0907", 2),
            session(4, "exam", "Hệ điều hành", "HĐH", at(1, 9, 30), 90, "G-G0301", 0),
            session(5, "class", "Mạng máy tính", "MMT", at(2, 12, 5), 145, "I-I0303", 3),
        ]
        return SnapshotPayload(version: 1, generatedAt: nowMs, tz: "Asia/Ho_Chi_Minh", sessions: sessions)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScheduleWidgetEntry>) -> Void) {
        let isTimelineDynamic = context.family == .systemSmall ||
            context.family == .systemMedium ||
            context.family == .systemLarge ||
            context.family == .accessoryRectangular ||
            context.family == .accessoryCircular ||
            context.family == .accessoryInline
        if isTimelineDynamic {
            let snapshot = readSnapshotFromAppGroup()
            let now = Date()
            let nowMs = Int64(now.timeIntervalSince1970 * 1000)
            var calendar = Calendar(identifier: .gregorian)
            if let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
                calendar.timeZone = tz
            }

            guard let snapshot = snapshot, snapshot.version == 1 else {
                let entry = ScheduleTimelineProvider.loadData(for: context.family)
                let nextUpdate = calendar.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
                completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
                return
            }

            var candidateDates: [Date] = [now]
            // Sinh mốc thời gian trượt cho 3 ngày liên tiếp (hôm nay, ngày mai, ngày kia)
            for dayOffset in 0..<3 {
                guard let targetDay = calendar.date(byAdding: .day, value: dayOffset, to: now) else { continue }
                let startOfDay = calendar.startOfDay(for: targetDay)
                if startOfDay > now {
                    candidateDates.append(startOfDay)
                }

                let dayStartMs = Int64(startOfDay.timeIntervalSince1970 * 1000)
                let daySessions = snapshot.sessions.filter {
                    $0.startMs >= dayStartMs && $0.startMs < dayStartMs + 86_400_000
                }

                for s in daySessions {
                    let sStart = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
                    let sEnd = Date(timeIntervalSince1970: Double(s.endMs) / 1000.0)
                    if sStart > now {
                        candidateDates.append(sStart)
                    }
                    if sEnd > now {
                        candidateDates.append(sEnd)
                    }
                }
            }

            // 2x2 và màn khoá: trong lúc đang có ca, vẽ lại mỗi 5 phút (trong 24 giờ tới)
            // để thanh tiến độ / vòng tròn và "còn N phút" chạy theo thời gian
            let needsProgressTicks = context.family == .systemSmall ||
                context.family == .accessoryRectangular ||
                context.family == .accessoryCircular ||
                context.family == .accessoryInline
            if needsProgressTicks {
                let tickInterval: TimeInterval = 5 * 60
                let horizon = now.addingTimeInterval(24 * 3600)
                for s in snapshot.sessions {
                    let sStart = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
                    let sEnd = Date(timeIntervalSince1970: Double(s.endMs) / 1000.0)
                    guard sEnd > now, sStart < horizon else { continue }
                    var tick = sStart.addingTimeInterval(tickInterval)
                    while tick < sEnd && tick < horizon {
                        if tick > now { candidateDates.append(tick) }
                        tick = tick.addingTimeInterval(tickInterval)
                    }
                }
            }

            let dayAfterThird = calendar.date(byAdding: .day, value: 3, to: now) ?? now.addingTimeInterval(3 * 86400)
            let reloadDate = calendar.startOfDay(for: dayAfterThird)
            candidateDates.append(reloadDate)

            // Trang lịch tuần do người dùng bấm ◀ ▶ hết hạn sau ttl: thêm mốc để widget tự về trang mặc định
            let pageExpiry = WeeklyPageState.read().setAt.addingTimeInterval(WeeklyPageState.ttl)
            if context.family == .systemLarge && pageExpiry > now {
                candidateDates.append(pageExpiry)
            }

            var sortedDates = Array(Set(candidateDates)).sorted()
            var policyDate = reloadDate
            // Lịch tuần: mỗi lần chạm ngày / ◀ ▶ là dựng lại cả timeline, mà mỗi mốc là một lần
            // tính và vẽ cả tuần. Chỉ giữ vài mốc gần nhất, tới mốc cuối thì xin timeline mới.
            let weeklyEntryCap = 4
            if context.family == .systemLarge && sortedDates.count > weeklyEntryCap {
                sortedDates = Array(sortedDates.prefix(weeklyEntryCap))
                policyDate = sortedDates[weeklyEntryCap - 1]
            }
            let entries = sortedDates.map { d in
                ScheduleTimelineProvider.buildEntry(
                    snapshot: snapshot, at: d, variant: variant, family: context.family,
                    weeklyPageOffset: WeeklyPageState.offset(at: d)
                )
            }

            completion(Timeline(entries: entries, policy: .after(policyDate)))
            return
        }

        let entry = ScheduleTimelineProvider.loadData(for: context.family)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }

    static func loadData(for family: WidgetFamily) -> ScheduleWidgetEntry {
        let appGroupId = TramKienAppGroup.id
        let userDefaults = UserDefaults(suiteName: appGroupId) ?? UserDefaults.standard

        let specificKey: String
        switch family {
        case .systemSmall:
            specificKey = "widget_schedule_data_single_day"
        case .systemMedium:
            specificKey = "widget_schedule_data_three_days"
        case .systemLarge:
            specificKey = "widget_schedule_data_seven_days"
        case .accessoryRectangular:
            specificKey = "widget_schedule_data_single_day"
        @unknown default:
            specificKey = "widget_schedule_data"
        }

        func readString(key: String) -> String? {
            userDefaults.string(forKey: key) ??
            userDefaults.string(forKey: "flutter." + key) ??
            UserDefaults.standard.string(forKey: key) ??
            UserDefaults.standard.string(forKey: "flutter." + key)
        }

        let scheduleJsonStr = readString(key: specificKey) ?? readString(key: "widget_schedule_data")
        let themeJsonStr = readString(key: "widget_theme_config")

        var scheduleData: ScheduleDataPayload? = nil
        if let jsonStr = scheduleJsonStr, let data = jsonStr.data(using: .utf8) {
            scheduleData = try? JSONDecoder().decode(ScheduleDataPayload.self, from: data)
        }

        var themeConfig: ThemeConfigPayload? = nil
        if let jsonStr = themeJsonStr, let data = jsonStr.data(using: .utf8) {
            themeConfig = try? JSONDecoder().decode(ThemeConfigPayload.self, from: data)
        }

        let days = scheduleData?.days ?? []
        let todayDay = days.first(where: { $0.isToday }) ?? days.first
        let todayClasses = todayDay?.classes ?? []
        let firstClass = todayClasses.first

        let isGlass = (themeConfig?.bgStyle == "system_glass" || themeConfig?.bgStyle == "frosted_glass")
        let isLoggedIn = (scheduleData != nil && !days.isEmpty)

        let widgetTitle: String
        let widgetSubtitle: String
        if !isLoggedIn {
            widgetTitle = "Trạm Kiến"
            widgetSubtitle = ""
        } else {
            widgetTitle = scheduleData?.widgetTitle ?? (family == .systemLarge ? "LỊCH TUẦN" : "LỊCH HỌC")
            widgetSubtitle = scheduleData?.widgetSubtitle ?? todayDay?.dateStr ?? ""
        }

        let snapshot = readSnapshotFromAppGroup()
        let today2x2Model = evaluateToday2x2(snapshot: snapshot, at: Date())
        let monthToday4x2Model = evaluateMonthToday4x2(snapshot: snapshot, at: Date())
        let threeDays4x2Model = evaluateThreeDays4x2(snapshot: snapshot, at: Date())
        let weekly4x4Model = evaluateWeekly4x4(snapshot: snapshot, at: Date())

        var lockScreenRectModel = evaluateLockScreenRectangular(snapshot: snapshot, at: Date())
        var lockScreenCircModel = evaluateLockScreenCircular(snapshot: snapshot, at: Date())
        var lockScreenInlnModel = evaluateLockScreenInline(snapshot: snapshot, at: Date())

        // Fallback cho Lock Screen nếu snapshot chưa có nhưng scheduleData có dữ liệu
        if snapshot == nil && isLoggedIn {
            if let fc = firstClass {
                let timeLine = fc.timeSlot.isEmpty ? "Hôm nay" : fc.timeSlot
                let roomLine = fc.room.isEmpty ? "" : "P.\(fc.room)"
                let line3Text = roomLine.isEmpty ? nil : roomLine

                lockScreenRectModel = LockScreenRectangularViewModel(
                    line1: "Lịch học · \(timeLine)",
                    line2: fc.courseName,
                    line3: line3Text,
                    isExam: fc.isExam == true,
                    endEstimated: false,
                    deepLinkUrl: "tramkien://schedule"
                )
                lockScreenCircModel = LockScreenCircularViewModel(
                    centerText: fc.timeSlot.isEmpty ? "\(todayClasses.count) môn" : fc.timeSlot,
                    progress: 0.0,
                    hasActiveSession: true,
                    deepLinkUrl: "tramkien://schedule"
                )
                let inlineText = fc.room.isEmpty ? "\(timeLine) \(fc.courseName)" : "\(timeLine) \(fc.courseName) · \(fc.room)"
                lockScreenInlnModel = LockScreenInlineViewModel(
                    text: inlineText,
                    deepLinkUrl: "tramkien://schedule"
                )
            } else {
                lockScreenRectModel = LockScreenRectangularViewModel(
                    line1: "Hôm nay",
                    line2: "Không có lịch học",
                    line3: nil,
                    isExam: false,
                    endEstimated: false,
                    deepLinkUrl: "tramkien://schedule"
                )
                lockScreenCircModel = LockScreenCircularViewModel(
                    centerText: "0 môn",
                    progress: 0.0,
                    hasActiveSession: false,
                    deepLinkUrl: "tramkien://schedule"
                )
                lockScreenInlnModel = LockScreenInlineViewModel(
                    text: "Hôm nay không có lịch học",
                    deepLinkUrl: "tramkien://schedule"
                )
            }
        }
        let effectiveLayout = themeConfig?.layoutMode ?? scheduleData?.layoutMode ?? "three_days"

        return ScheduleWidgetEntry(
            date: Date(),
            title: widgetTitle,
            subtitle: widgetSubtitle,
            dayLabel: todayDay?.dayLabel ?? "HÔM NAY",
            weekdayStr: todayDay?.weekdayStr ?? "T2",
            dateStr: todayDay?.dateStr ?? "",
            courseName: firstClass?.courseName ?? "",
            classCode: firstClass?.classCode ?? "",
            timeSlot: firstClass?.timeSlot ?? "",
            room: firstClass?.room ?? "",
            showTeacher: themeConfig?.showTeacher ?? false,
            showClassCode: themeConfig?.showClassCode ?? false,
            isGlass: isGlass,
            bgColorHex: themeConfig?.bgColorHex ?? "#1C1C1E",
            bgOpacity: themeConfig?.bgOpacity ?? 0.85,
            accentColorHex: themeConfig?.accentColorHex ?? "#1D64F2",
            primaryColorHex: themeConfig?.textPrimaryHex ?? "#FFFFFF",
            secondaryColorHex: themeConfig?.textSecondaryHex ?? "#98989D",
            days: days,
            todayClasses: todayClasses,
            isLoggedIn: isLoggedIn,
            today2x2: today2x2Model,
            monthToday4x2: monthToday4x2Model,
            threeDays4x2: threeDays4x2Model,
            weekly4x4: weekly4x4Model,
            lockScreenRectangular: lockScreenRectModel,
            lockScreenCircular: lockScreenCircModel,
            lockScreenInline: lockScreenInlnModel,
            layoutMode: effectiveLayout
        )
    }
}

// MARK: - Widget Views

func formatStartTime(_ timeSlot: String) -> String {
    let raw = timeSlot.components(separatedBy: CharacterSet(charactersIn: "–-")).first?.trimmingCharacters(in: .whitespaces) ?? ""
    if raw.isEmpty { return "" }
    let firstToken = raw.components(separatedBy: " ").first?.trimmingCharacters(in: .whitespaces) ?? ""
    if firstToken.contains(":") {
        let parts = firstToken.components(separatedBy: ":")
        if let h = Int(parts[0].trimmingCharacters(in: .whitespaces)) {
            let m = parts.count > 1 ? Int(parts[1].trimmingCharacters(in: .whitespaces)) : nil
            if let m = m, m > 0 {
                return "\(h)h\(String(format: "%02d", m))"
            } else {
                return "\(h)h"
            }
        }
    }
    if firstToken.lowercased().hasSuffix("h") {
        let numPart = String(firstToken.dropLast())
        if let h = Int(numPart) {
            return "\(h)h"
        }
        return firstToken
    }
    if let h = Int(firstToken) {
        return "\(h)h"
    }
    return firstToken
}

func extractStartTime(_ timeSlot: String) -> String {
    return formatStartTime(timeSlot)
}

func extractEndTime(_ timeSlot: String) -> String {
    let parts = timeSlot.components(separatedBy: CharacterSet(charactersIn: "–-"))
    if parts.count <= 1 { return "" }
    let raw = parts[1].trimmingCharacters(in: .whitespaces)
    if raw.isEmpty { return "" }
    let firstToken = raw.components(separatedBy: " ").first?.trimmingCharacters(in: .whitespaces) ?? ""
    if firstToken.isEmpty { return "" }
    var formatted = firstToken
    if firstToken.contains(":") {
        let colonParts = firstToken.components(separatedBy: ":")
        if let h = Int(colonParts[0].trimmingCharacters(in: .whitespaces)) {
            let m = colonParts.count > 1 ? Int(colonParts[1].trimmingCharacters(in: .whitespaces)) : nil
            if let m = m, m > 0 {
                formatted = "\(h)h\(String(format: "%02d", m))"
            } else {
                formatted = "\(h)h"
            }
        }
    } else if firstToken.lowercased().hasSuffix("h") {
        let numPart = String(firstToken.dropLast())
        if let h = Int(numPart) {
            formatted = "\(h)h"
        }
    } else if let h = Int(firstToken) {
        formatted = "\(h)h"
    }
    return formatted.isEmpty ? "" : "- \(formatted)"
}

struct Today2x2SwiftUIView: View {
    @Environment(\.colorScheme) var colorScheme
    let viewModel: Today2x2ViewModel

    var body: some View {
        let isDark = colorScheme == .dark
        let bgColor = isDark ? (Color(hex: "#262624") ?? Color.black) : Color.white
        let borderColor = isDark ? (Color(hex: "#3D3D3A") ?? Color.gray) : (Color(hex: "#E5E5E5") ?? Color.gray)
        let textPrimary = isDark ? (Color(hex: "#F1EFE8") ?? Color.white) : (Color(hex: "#1F1F1E") ?? Color.black)
        let textSecondary = isDark ? (Color(hex: "#B4B2A9") ?? Color.gray) : (Color(hex: "#5F5E5A") ?? Color.gray)
        let accentColor = isDark ? (Color(hex: "#85B7EB") ?? Color.blue) : (Color(hex: "#185FA5") ?? Color.blue)
        let examTextColor = isDark ? (Color(hex: "#F7C1C1") ?? Color.red) : (Color(hex: "#791F1F") ?? Color.red)

        let labelColor: Color = {
            if viewModel.statusLabel == "Đang thi" || viewModel.statusLabel == "Lịch thi" {
                return examTextColor
            } else if viewModel.statusLabel == "Đang học" {
                return accentColor
            }
            return textSecondary
        }()

        VStack(alignment: .leading, spacing: 0) {
            // 1. Nhãn trạng thái (cỡ 11, font vừa 500)
            if !viewModel.statusLabel.isEmpty {
                Text(viewModel.statusLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(labelColor)
                    .lineLimit(1)
                Spacer().frame(height: 6)
            }

            // 2. Tên môn / Trạng thái trống (cỡ 15.5 cho môn chính, font semibold)
            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.displayTitle)
                    .font(.system(size: viewModel.hasSession ? 15.5 : 13, weight: .semibold))
                    .foregroundColor(textPrimary)
                    .lineLimit(viewModel.hasSession ? 2 : 2)
                    .lineSpacing(1.5)

                // 3. Dòng thông tin phụ: "HH:mm · phòng" (cỡ 11.5, màu chữ phụ)
                if !viewModel.subInfo.isEmpty {
                    Text(viewModel.subInfo)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundColor(textSecondary)
                        .lineLimit(1)
                }
            }

            // 4. Thanh tiến độ ca học (cao 3.5dp, bo góc 2dp, ngay dưới môn hiện tại)
            if viewModel.showProgressBar {
                Spacer().frame(height: 5)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(borderColor)
                            .frame(height: 3.5)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(viewModel.isExam ? examTextColor : accentColor)
                            .frame(width: geo.size.width * CGFloat(min(max(viewModel.progress, 0.0), 1.0)), height: 3.5)
                    }
                }
                .frame(height: 3.5)
                Spacer().frame(height: 3)
            }

            // 5. Dòng đếm ngược đáy: Cỡ 10.5, màu phụ ("Còn N phút")
            if let countdown = viewModel.countdownIos, !countdown.isEmpty {
                Text(countdown)
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            // 6. Ca tiếp theo (nếu có)
            if let nLabel = viewModel.nextSessionLabel, let nSubject = viewModel.nextSessionSubject {
                Rectangle()
                    .fill(borderColor)
                    .frame(height: 0.8)
                    .padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 1) {
                    Text(nLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(textSecondary)
                        .lineLimit(1)
                    Text(nSubject)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(viewModel.isNextExam ? examTextColor : textPrimary)
                        .lineLimit(1)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(bgColor)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(borderColor, lineWidth: 0.5)
        )
        .widgetURL(URL(string: viewModel.deepLinkUrl))
    }
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: Bước 3 - Month + Today 4x2 View

// MARK: - Bảng màu chung cho widget 3 Ngày / Tháng
// Nền và chữ chính/phụ giữ như các widget khác; màu môn chỉ dùng cho chấm/điểm đánh dấu,
// chữ luôn trung tính (chữ chính ≥ 7:1, chữ phụ/mờ ≥ 4.5:1, chấm màu ≥ 3:1 so với nền).

struct WidgetPalette {
    let bg: Color
    let border: Color
    let t1: Color
    let t2: Color
    let t3: Color
    let line: Color
    let acc: Color
    let accTint: Color
    let exam: Color
    let examTint: Color
    let ok: Color
    private let subjects: [Color]

    init(dark: Bool) {
        func c(_ hex: String) -> Color { Color(hex: hex) ?? .gray }
        bg = dark ? c("#262624") : .white
        border = dark ? c("#3D3D3A") : c("#E5E5E5")
        t1 = dark ? c("#F1EFE8") : c("#1F1F1E")
        t2 = dark ? c("#B4B2A9") : c("#5F5E5A")
        t3 = dark ? c("#96948C") : c("#6B6A65")
        line = dark ? c("#45443F") : c("#E2E1DC")
        acc = dark ? c("#8CB8F2") : c("#0B5CAD")
        accTint = dark ? c("#23324A") : c("#E6EFFA")
        exam = dark ? c("#FF9A8F") : c("#B42318")
        examTint = dark ? c("#3B2523") : c("#FDECEA")
        ok = dark ? c("#6FD39A") : c("#1E7A46")
        subjects = (dark
            ? ["#7FAEFF", "#4FD1A1", "#B79BFF", "#4FD3E0", "#FFA36B", "#F48FC6", "#C3D15A", "#97A8FF"]
            : ["#2F6FDB", "#11845B", "#7A4FD6", "#0B7F8E", "#C2410C", "#B5367A", "#5F6E0E", "#3D57E0"]).map { c($0) }
    }

    func subject(_ index: Int) -> Color {
        subjects[((index % subjects.count) + subjects.count) % subjects.count]
    }
}

struct WidgetExamTag: View {
    let palette: WidgetPalette
    var scale: CGFloat = 1

    var body: some View {
        Text("THI")
            .font(.system(size: 8.5 * scale, weight: .bold))
            .foregroundColor(palette.exam)
            .padding(.horizontal, 4 * scale)
            .padding(.vertical, 1 * scale)
            .background(RoundedRectangle(cornerRadius: 4 * scale).fill(palette.examTint))
            .fixedSize()
    }
}

/// Điểm đánh dấu dòng thời gian: rỗng viền màu môn (sắp tới), đặc màu nhấn (đang học), xám (đã qua)
struct WidgetTimelineMarker: View {
    let state: WidgetRowState
    let color: Color
    let palette: WidgetPalette
    var size: CGFloat = 8

    var body: some View {
        let fill: Color = state == .now ? palette.acc : (state == .past ? palette.line : palette.bg)
        let stroke: Color = state == .now ? palette.acc : (state == .past ? palette.line : color)
        ZStack {
            Circle().fill(fill)
            Circle().strokeBorder(stroke, lineWidth: 2 * size / 8)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Tháng + Hôm nay (4x2): lưới chấm học/thi, danh sách chấm không nền

struct MonthToday4x2SwiftUIView: View {
    @Environment(\.colorScheme) var colorScheme
    let viewModel: MonthToday4x2ViewModel

    var body: some View {
        let p = WidgetPalette(dark: colorScheme == .dark)
        let weeks = max(1, viewModel.cells.count / 7)
        // Tháng 6 tuần: thu vòng "hôm nay" và chấm cho vừa chiều cao
        let dense = weeks >= 6
        let dayCircle: CGFloat = dense ? 14 : 16
        let dotSize: CGFloat = dense ? 3.5 : 4
        let dotGap: CGFloat = dense ? 0 : 1

        GeometryReader { geo in
        HStack(alignment: .top, spacing: 10) {
            // Lưới tháng: 45% bề ngang, các hàng tuần chia đều chiều cao
            VStack(spacing: 0) {
                Text(viewModel.monthTitle)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(p.t1)
                    .lineLimit(1)
                    .padding(.bottom, 2)
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(viewModel.weekdayHeaders[i])
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(p.t3)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.bottom, 1)
                ForEach(0..<weeks, id: \.self) { w in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            let idx = w * 7 + i
                            if idx < viewModel.cells.count, let cell = viewModel.cells[idx] {
                                Link(destination: URL(string: cell.deepLink) ?? URL(string: "tramkien://schedule")!) {
                                    VStack(spacing: dotGap) {
                                        ZStack {
                                            if cell.isToday {
                                                Circle().fill(p.acc)
                                            }
                                            Text("\(cell.day)")
                                                .font(.system(size: 9.5, weight: cell.isToday ? .bold : .regular))
                                                .monospacedDigit()
                                                .foregroundColor(cell.isToday ? p.bg
                                                    : (cell.isOtherMonth ? p.t3.opacity(0.55) : (i == 6 ? p.t3 : p.t1)))
                                        }
                                        .frame(width: dayCircle, height: dayCircle)
                                        // Tối đa 2 chấm: xanh = có học, đỏ = có thi
                                        HStack(spacing: 1.5) {
                                            if cell.hasClasses {
                                                Circle().fill(cell.isOtherMonth ? p.t3.opacity(0.45) : p.acc).frame(width: dotSize, height: dotSize)
                                            }
                                            if cell.hasExam {
                                                Circle().fill(cell.isOtherMonth ? p.t3.opacity(0.45) : p.exam).frame(width: dotSize, height: dotSize)
                                            }
                                        }
                                        .frame(height: dotSize)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(width: (geo.size.width - 10) * 0.45)
            .frame(maxHeight: .infinity, alignment: .top)

            // Hôm nay
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(viewModel.todayTitle)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(p.acc)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if !viewModel.todayCount.isEmpty {
                        Text(viewModel.todayCount)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(p.t2)
                            .lineLimit(1)
                    }
                }

                if let empty = viewModel.emptyText, viewModel.rows.isEmpty {
                    if let done = viewModel.doneLine {
                        Text(done)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(p.ok)
                    }
                    Text(empty)
                        .font(.system(size: 10.5))
                        .foregroundColor(p.t3)
                } else {
                    if let pastLine = viewModel.pastLine {
                        Text(pastLine)
                            .font(.system(size: 10.5))
                            .foregroundColor(p.ok)
                            .lineLimit(1)
                    }
                    if let done = viewModel.doneLine {
                        Text(done)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(p.ok)
                            .lineLimit(1)
                    }
                    if let section = viewModel.sectionLabel {
                        Text(section.uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.4)
                            .foregroundColor(p.t3)
                            .lineLimit(1)
                    }
                    // Dòng thời gian: mỗi môn 2 hàng — hàng 1 giờ (trái) … phòng (phải), hàng 2 tên môn
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(viewModel.rows) { r in
                            Link(destination: URL(string: r.deepLink) ?? URL(string: "tramkien://schedule")!) {
                                HStack(alignment: .top, spacing: 5) {
                                    WidgetTimelineMarker(
                                        state: r.state,
                                        color: r.isExam ? p.exam : p.subject(r.colorIndex),
                                        palette: p
                                    )
                                    .padding(.top, 3)
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 4) {
                                            Text(r.timeStr)
                                                .font(.system(size: 11, weight: .semibold))
                                                .monospacedDigit()
                                                .foregroundColor(r.state == .now ? p.acc : (r.state == .past ? p.t3 : p.t1))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                            Spacer(minLength: 0)
                                            // Phòng không bao giờ bị "…"
                                            Text(r.roomStr)
                                                .font(.system(size: 10))
                                                .foregroundColor(r.state == .past ? p.t3 : p.t2)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                        }
                                        // Nhãn THI căn giữa theo chiều dọc với tên môn
                                        HStack(alignment: .center, spacing: 3) {
                                            if r.isExam {
                                                WidgetExamTag(palette: p)
                                            }
                                            Text(r.name)
                                                .font(.system(size: 10.5, weight: r.state == .now ? .semibold : .medium))
                                                .foregroundColor(r.state == .past ? p.t3 : p.t1)
                                                .lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                    .background(alignment: .topLeading) {
                        // Đường nối dọc của dòng thời gian
                        Rectangle()
                            .fill(p.line)
                            .frame(width: 1.5)
                            .padding(.vertical, 6)
                            .padding(.leading, 3.25)
                    }
                    Spacer(minLength: 0)
                    if let more = viewModel.moreLabel {
                        Text(more)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(p.t2)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(p.bg)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(p.border, lineWidth: 0.5)
        )
        .widgetURL(URL(string: "tramkien://schedule"))
    }
}

// MARK: - 3 Ngày (4x2): dòng thời gian

struct ThreeDays4x2SwiftUIView: View {
    @Environment(\.colorScheme) var colorScheme
    let viewModel: ThreeDays4x2ViewModel

    var body: some View {
        let p = WidgetPalette(dark: colorScheme == .dark)

        GeometryReader { geo in
            // Mọi kích thước theo tỷ lệ bề ngang widget (mốc 338pt), giới hạn 0.9 – 1.1
            let k = min(1.1, max(0.9, geo.size.width / 338))
            content(p: p, k: k)
                .padding(.horizontal, 8 * k)
                .padding(.vertical, 10 * k)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(p.bg)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(p.border, lineWidth: 0.5)
        )
        .widgetURL(URL(string: "tramkien://schedule"))
    }

    @ViewBuilder
    private func content(p: WidgetPalette, k: CGFloat) -> some View {
        if !viewModel.hasSnapshot {
            VStack {
                Spacer()
                Text(viewModel.authMessage ?? "Đăng nhập để xem lịch")
                    .font(.system(size: 12 * k, weight: .medium))
                    .foregroundColor(p.t2)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            HStack(alignment: .top, spacing: 8 * k) {
                ForEach(viewModel.columns) { col in
                    column(col, p: p, k: k)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    private func column(_ col: ThreeDaysColumnPayload, p: WidgetPalette, k: CGFloat) -> some View {
        let marker = 8 * k
        // Có dòng "✓ N môn đã xong" thì thu khoảng cách dọc 5 → 3 để vẫn đủ chỗ cho 3 môn
        return VStack(alignment: .leading, spacing: (col.pastLine == nil ? 5 : 3) * k) {
            HStack(alignment: .firstTextBaseline, spacing: 3 * k) {
                Text(col.title)
                    .font(.system(size: 11 * k, weight: .semibold))
                    .foregroundColor(col.isToday ? p.acc : p.t1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 2 * k)
                if let count = col.countLabel {
                    Text(count)
                        .font(.system(size: 9.5 * k, weight: .semibold))
                        .foregroundColor(p.t2)
                        .lineLimit(1)
                        .fixedSize()
                }
            }

            if let past = col.pastLine {
                Text(past)
                    .font(.system(size: 10 * k, weight: .semibold))
                    .foregroundColor(p.ok)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            if let empty = col.emptyText {
                Spacer(minLength: 0)
                Text(empty)
                    .font(.system(size: 10.5 * k))
                    .foregroundColor(p.t3)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 4 * k) {
                    ForEach(col.rows) { r in
                        Link(destination: URL(string: r.deepLink) ?? URL(string: "tramkien://schedule")!) {
                            HStack(alignment: .top, spacing: 4 * k) {
                                WidgetTimelineMarker(
                                    state: r.state,
                                    color: r.isExam ? p.exam : p.subject(r.colorIndex),
                                    palette: p,
                                    size: marker
                                )
                                .padding(.top, 3 * k)
                                VStack(alignment: .leading, spacing: 1 * k) {
                                    // Giờ góc trái, phòng góc phải, cùng một dòng;
                                    // không bao giờ bị "…": thiếu chỗ thì chữ tự thu nhỏ
                                    HStack(spacing: 3 * k) {
                                        Text(r.timeStr)
                                            .font(.system(size: 11 * k, weight: .semibold).monospacedDigit())
                                            .foregroundColor(r.state == .now ? p.acc : (r.state == .past ? p.t3 : p.t1))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)
                                        Spacer(minLength: 0)
                                        if !r.roomStr.isEmpty {
                                            Text(r.roomStr)
                                                .font(.system(size: 11 * k))
                                                .foregroundColor(r.state == .past ? p.t3 : p.t2)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                        }
                                    }
                                    // Nhãn THI căn theo hàng đầu của tên môn (tên có thể 2 hàng), không theo chân chữ
                                    HStack(alignment: .top, spacing: 3 * k) {
                                        if r.isExam {
                                            WidgetExamTag(palette: p, scale: k)
                                                .padding(.top, 0.5 * k)
                                        }
                                        Text(r.name)
                                            .font(.system(size: 11 * k, weight: .medium))
                                            .foregroundColor(r.state == .past ? p.t3 : p.t1)
                                            .lineLimit(col.nameLines)
                                    }
                                }
                                // Chiếm hết bề ngang để phòng sát mép phải, thẳng với "N môn" ở tiêu đề
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                .background(alignment: .topLeading) {
                    // Đường nối dọc của dòng thời gian
                    Rectangle()
                        .fill(p.line)
                        .frame(width: 1.5)
                        .padding(.vertical, 6 * k)
                        .padding(.leading, (marker - 1.5) / 2)
                }

                Spacer(minLength: 0)
                // Dòng cuối cột căn giữa theo cột
                if let done = col.doneLabel {
                    Text(done)
                        .font(.system(size: 10 * k, weight: .semibold))
                        .foregroundColor(p.ok)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                if let more = col.moreLabel {
                    Text(more)
                        .font(.system(size: 9.5 * k, weight: .semibold))
                        .foregroundColor(p.t2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
    }
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: Bước 5 - Weekly 4x4 View

struct Weekly4x4SwiftUIView: View {
    @Environment(\.colorScheme) var colorScheme
    let viewModel: Weekly4x4ViewModel

    var body: some View {
        let isDark = colorScheme == .dark
        let bgColor = isDark ? (Color(hex: "#262624") ?? Color.black) : Color.white
        let borderColor = isDark ? (Color(hex: "#3D3D3A") ?? Color.gray) : (Color(hex: "#E5E5E5") ?? Color.gray)
        let textPrimary = isDark ? (Color(hex: "#F1EFE8") ?? Color.white) : (Color(hex: "#1F1F1E") ?? Color.black)
        let textSecondary = isDark ? (Color(hex: "#B4B2A9") ?? Color.gray) : (Color(hex: "#5F5E5A") ?? Color.gray)
        let textDimmed = Color(hex: "#888780") ?? Color.gray
        let accentColor = isDark ? (Color(hex: "#85B7EB") ?? Color.blue) : (Color(hex: "#185FA5") ?? Color.blue)
        let accentOn = isDark ? (Color(hex: "#042C53") ?? Color.black) : Color.white
        let examColor = isDark ? (Color(hex: "#F7C1C1") ?? Color.red) : (Color(hex: "#791F1F") ?? Color.red)

        let lightColors: [(bg: Color, text: Color)] = [
            (Color(hex: "#EFF6FF") ?? .blue, Color(hex: "#2563EB") ?? .blue),
            (Color(hex: "#ECFDF5") ?? .green, Color(hex: "#059669") ?? .green),
            (Color(hex: "#F5F3FF") ?? .purple, Color(hex: "#7C3AED") ?? .purple),
            (Color(hex: "#F0FDFA") ?? .teal, Color(hex: "#0D9488") ?? .teal),
            (Color(hex: "#ECFEFF") ?? .teal, Color(hex: "#0891B2") ?? .teal),
            (Color(hex: "#F0F9FF") ?? .blue, Color(hex: "#0284C7") ?? .blue),
            (Color(hex: "#F0F9FF") ?? .blue, Color(hex: "#0369A1") ?? .blue),
            (Color(hex: "#EEF2FF") ?? .indigo, Color(hex: "#4F46E5") ?? .indigo),
        ]
        let darkColors: [(bg: Color, text: Color)] = [
            (Color(hex: "#1E3A8A") ?? .blue, Color(hex: "#60A5FA") ?? .blue),
            (Color(hex: "#064E3B") ?? .green, Color(hex: "#34D399") ?? .green),
            (Color(hex: "#4C1D95") ?? .purple, Color(hex: "#A78BFA") ?? .purple),
            (Color(hex: "#134E4A") ?? .teal, Color(hex: "#2DD4BF") ?? .teal),
            (Color(hex: "#164E63") ?? .teal, Color(hex: "#22D3EE") ?? .teal),
            (Color(hex: "#0C4A6E") ?? .blue, Color(hex: "#38BDF8") ?? .blue),
            (Color(hex: "#0C4A6E") ?? .blue, Color(hex: "#38BDF8") ?? .blue),
            (Color(hex: "#312E81") ?? .indigo, Color(hex: "#818CF8") ?? .indigo),
        ]

        VStack(alignment: .leading, spacing: 6) {
            // 1. Dòng tiêu đề: "Tuần dd/MM – dd/MM"
            HStack {
                Spacer()
                Text(viewModel.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(textPrimary)
                    .lineLimit(1)
                Spacer()
            }

            // 2. Dải 7 ngày
            HStack(spacing: 0) {
                ForEach(0..<viewModel.daysStrip.count, id: \.self) { i in
                    let day = viewModel.daysStrip[i]
                    let dayLabelColor: Color = {
                        if day.isToday { return accentColor }
                        if day.isPastDay { return textDimmed }
                        return textSecondary
                    }()
                    let dateColor: Color = {
                        if day.isToday { return accentOn }
                        if day.isPastDay { return textDimmed }
                        return textPrimary
                    }()

                    WeeklyDayJump(day: i, dateIso: day.dateIso) {
                    VStack(spacing: 4) {
                        Text(day.weekday)
                            .font(.system(size: 11, weight: day.isToday ? .semibold : .regular))
                            .foregroundColor(dayLabelColor)

                        if day.isToday {
                            Text(day.dateText)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(dateColor)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(accentColor))
                        } else {
                            Text(day.dateText)
                                .font(.system(size: 10, weight: .regular))
                                .foregroundColor(dateColor)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    }
                }
            }

            Divider()
                .background(borderColor)

            // 3. Danh sách chi tiết hoặc Empty State
            if !viewModel.hasSnapshot {
                Spacer()
                HStack {
                    Spacer()
                    Text(viewModel.authMessage ?? "Đăng nhập để xem lịch")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(textSecondary)
                    Spacer()
                }
                Spacer()
            } else {
                let isAdaptive = viewModel.isAdaptive
                let rowSpacing: CGFloat = isAdaptive ? 4 : 2
                let items = viewModel.items
                VStack(alignment: .leading, spacing: rowSpacing) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        switch item {
                        case .header(let group):
                            let headerColor: Color = group.isToday ? accentColor : textPrimary
                            Text(group.headerTitle)
                                .font(.system(size: isAdaptive ? 12.5 : 11, weight: .semibold))
                                .foregroundColor(headerColor)
                                .padding(.top, isAdaptive ? 8 : 4)
                        case .session(let s):
                            let barColor: Color = {
                                if s.isPast {
                                    return isDark ? (Color(hex: "#444441") ?? .gray) : (Color(hex: "#D3D1C7") ?? .gray)
                                } else if s.isExam {
                                    return Color(hex: "#E24B4A") ?? .red
                                } else {
                                    let palette = isDark ? darkColors : lightColors
                                    let safeIdx = min(max(s.colorIndex, 0), 7)
                                    return palette[safeIdx].text
                                }
                            }()
                            let titleColor: Color = {
                                if s.isPast {
                                    return textDimmed
                                } else if s.isExam {
                                    return examColor
                                } else {
                                    return textPrimary
                                }
                            }()

                            // Dòng thời gian: đường nối chỉ giữa các môn liền nhau trong cùng ngày
                            let hasPrev: Bool = {
                                if idx > 0, case .session = items[idx - 1] { return true }
                                return false
                            }()
                            let hasNext: Bool = {
                                if idx + 1 < items.count, case .session = items[idx + 1] { return true }
                                return false
                            }()
                            let lineColor = isDark ? (Color(hex: "#45443F") ?? .gray) : (Color(hex: "#E2E1DC") ?? .gray)
                            let markerFill: Color = s.isNow ? accentColor : (s.isPast ? barColor : bgColor)
                            let markerStroke: Color = s.isNow ? accentColor : barColor

                            Link(destination: URL(string: s.deepLink) ?? URL(string: "tramkien://schedule")!) {
                            HStack(alignment: .center, spacing: isAdaptive ? 5 : 6) {
                                VStack(spacing: 0) {
                                    Rectangle().fill(hasPrev ? lineColor : Color.clear).frame(width: 1.5).frame(maxHeight: .infinity)
                                    ZStack {
                                        Circle().fill(markerFill)
                                        Circle().strokeBorder(markerStroke, lineWidth: 2)
                                    }
                                    .frame(width: 8, height: 8)
                                    Rectangle().fill(hasNext ? lineColor : Color.clear).frame(width: 1.5).frame(maxHeight: .infinity)
                                }
                                // Kéo đường nối qua khoảng cách giữa hai dòng
                                .padding(.vertical, -rowSpacing / 2)
                                .frame(width: 8)

                                Text(s.timeStr)
                                    .font(.system(size: isAdaptive ? 12 : 11, weight: .medium))
                                    .foregroundColor(s.isPast ? textDimmed : textSecondary)
                                    .frame(width: isAdaptive ? 36 : 34, alignment: .leading)

                                Text(s.displayTitle)
                                    .font(.system(size: isAdaptive ? 13.5 : 11, weight: s.isExam ? .semibold : .medium))
                                    .foregroundColor(titleColor)
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                Spacer(minLength: 6)

                                if !s.roomStr.isEmpty {
                                    Text(s.roomStr)
                                        .font(.system(size: isAdaptive ? 12 : 11, weight: .regular))
                                        .foregroundColor(s.isPast ? textDimmed : textSecondary)
                                        .fixedSize()
                                }
                            }
                            .frame(height: isAdaptive ? 28 : 19)
                            }
                        case .emptyDays(let empty):
                            let parts = empty.displayTitle.components(separatedBy: ":")
                            let dayLabel = parts.first?.trimmingCharacters(in: .whitespaces) ?? ""
                            let statusLabel = parts.count > 1 ? parts.dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces) : "Không có lịch"
                            let dayColWidth: CGFloat = isAdaptive ? 49 : 43.0
                            HStack(alignment: .center, spacing: isAdaptive ? 5 : 6) {
                                Text(dayLabel)
                                    .font(.system(size: isAdaptive ? 12 : 11, weight: .regular))
                                    .foregroundColor(textSecondary)
                                    .frame(width: dayColWidth, alignment: .leading)
                                Text(statusLabel)
                                    .font(.system(size: isAdaptive ? 13.5 : 11, weight: .regular))
                                    .foregroundColor(textDimmed)
                                Spacer()
                            }
                            .frame(height: isAdaptive ? 28 : 19)
                        }
                    }
                }

                if viewModel.pageCount > 1 {
                    Spacer(minLength: 0)
                    WeeklyPagerRow(pageIndex: viewModel.pageIndex, pageCount: viewModel.pageCount, color: textSecondary)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(bgColor)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(borderColor, lineWidth: 0.5)
        )
        .widgetURL(URL(string: "tramkien://schedule"))
    }
}

// MARK: - Weekly 4x4 phân trang: nút ◀ ▶ (iOS 17+, widget không cuộn được)

/// Lệch trang so với trang mặc định, lưu trong App Group; hết hạn sau ttl để widget tự về trang có tiết sắp tới.
enum WeeklyPageState {
    static let offsetKey = "widget_weekly_page_offset"
    static let setAtKey = "widget_weekly_page_offset_at"
    static let ttl: TimeInterval = 30 * 60

    static func read() -> (offset: Int, setAt: Date) {
        let defaults = UserDefaults(suiteName: TramKienAppGroup.id)
        return (defaults?.integer(forKey: offsetKey) ?? 0,
                Date(timeIntervalSince1970: defaults?.double(forKey: setAtKey) ?? 0))
    }

    static func offset(at date: Date) -> Int {
        let state = read()
        return date.timeIntervalSince(state.setAt) < ttl ? state.offset : 0
    }

    static func save(offset: Int, at date: Date) {
        let defaults = UserDefaults(suiteName: TramKienAppGroup.id)
        defaults?.set(offset, forKey: offsetKey)
        defaults?.set(date.timeIntervalSince1970, forKey: setAtKey)
    }
}

@available(iOS 17.0, *)
struct WeeklyJumpIntent: AppIntent {
    static let title: LocalizedStringResource = "Chuyển tới ngày trong lịch tuần"

    @Parameter(title: "Ngày (0 = T2)")
    var day: Int

    init() {}

    init(day: Int) {
        self.day = day
    }

    /// Chuyển widget tới trang chứa ngày được chạm; hết hạn sau ttl như nút ◀ ▶
    func perform() async throws -> some IntentResult {
        let now = Date()
        let model = evaluateWeekly4x4(snapshot: readSnapshotFromAppGroup(), at: now, pageOffset: 0)
        if day >= 0, day < model.dayPage.count, model.dayPage[day] >= 0 {
            WeeklyPageState.save(offset: model.dayPage[day] - model.defaultPageIndex, at: now)
        }
        return .result()
    }
}

/// Ô ngày ở dải T2…CN: iOS 17+ chạm để chuyển trang trong widget; iOS cũ mở app ở ngày đó
struct WeeklyDayJump<Content: View>: View {
    let day: Int
    let dateIso: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOSApplicationExtension 17.0, iOS 17.0, *) {
            Button(intent: WeeklyJumpIntent(day: day)) { content() }
                .buttonStyle(.plain)
        } else {
            Link(destination: URL(string: "tramkien://schedule?date=\(dateIso)") ?? URL(string: "tramkien://schedule")!) {
                content()
            }
        }
    }
}

@available(iOS 17.0, *)
struct WeeklyPageIntent: AppIntent {
    static let title: LocalizedStringResource = "Chuyển trang lịch tuần"

    @Parameter(title: "Bước")
    var delta: Int

    init() {}

    init(delta: Int) {
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        let now = Date()
        let requested = WeeklyPageState.offset(at: now) + delta
        // evaluateWeekly4x4 kẹp trang trong [0, pageCount-1]; lưu lại lệch đã kẹp
        let model = evaluateWeekly4x4(snapshot: readSnapshotFromAppGroup(), at: now, pageOffset: requested)
        WeeklyPageState.save(offset: model.pageIndex - model.defaultPageIndex, at: now)
        return .result()
    }
}

struct WeeklyPagerRow: View {
    let pageIndex: Int
    let pageCount: Int
    let color: Color

    var body: some View {
        HStack {
            pagerButton(delta: -1, systemName: "chevron.left", enabled: pageIndex > 0)
            Spacer()
            Text("\(pageIndex + 1)/\(pageCount)")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(color)
            Spacer()
            pagerButton(delta: 1, systemName: "chevron.right", enabled: pageIndex < pageCount - 1)
        }
        .frame(height: 22)
    }

    @ViewBuilder
    private func pagerButton(delta: Int, systemName: String, enabled: Bool) -> some View {
        let icon = Image(systemName: systemName)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(color.opacity(enabled ? 1.0 : 0.3))
            .frame(width: 44, height: 22)
        if #available(iOSApplicationExtension 17.0, iOS 17.0, *) {
            Button(intent: WeeklyPageIntent(delta: delta)) { icon }
                .buttonStyle(.plain)
                .disabled(!enabled)
        } else {
            icon
        }
    }
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Bước 6: Lock Screen Views (iOS 16+)

struct LockScreenRectangularSwiftUIView: View {
    let model: LockScreenRectangularViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                if let symbol = model.icon.systemName {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .bold))
                }
                Text(model.line1)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
            }
            if !model.line2.isEmpty {
                Text(model.line2)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            if let line3 = model.line3, !line3.isEmpty {
                Text(line3)
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        // Chừa lề phải để chữ không dính vào widget tròn bên cạnh
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetAccentable()
        .widgetURL(URL(string: model.deepLinkUrl))
    }
}

struct LockScreenCircularSwiftUIView: View {
    let model: LockScreenCircularViewModel

    /// Tên viết tắt tự thu nhỏ theo độ dài, tối đa 2 dòng (logic viết tắt giữ nguyên)
    private var nameSize: CGFloat {
        let n = model.name.count
        if n <= 6 { return 13 }
        if n <= 9 { return 11.5 }
        if n <= 12 { return 10.5 }
        return 9.5
    }

    /// Có vòng tiến độ thì khối chữ thu hẹp để nằm gọn trong vòng
    private func content(maxWidth: CGFloat) -> some View {
        VStack(spacing: 1) {
            if !model.topTime.isEmpty {
                HStack(spacing: 2) {
                    if let symbol = model.icon.systemName {
                        Image(systemName: symbol)
                            .font(.system(size: 8, weight: .bold))
                    }
                    Text(model.topTime)
                        .font(.system(size: 9.5, weight: .bold))
                        .monospacedDigit()
                }
            }
            Text(model.name)
                .font(.system(size: nameSize, weight: .heavy))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
            if !model.bottom.isEmpty {
                Text(model.bottom)
                    .font(.system(size: 8.5, weight: .semibold))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: maxWidth)
    }

    var body: some View {
        Group {
            if model.name.isEmpty {
                // Chưa có dữ liệu (bố cục cũ)
                Gauge(value: model.progress, in: 0.0...1.0) {
                    Image(systemName: "calendar")
                } currentValueLabel: {
                    Text(model.centerText)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .minimumScaleFactor(0.7)
                }
                .gaugeStyle(.accessoryCircular)
            } else if model.hasActiveSession {
                // Vòng chỉ chạy khi đang học/thi
                Gauge(value: model.progress, in: 0.0...1.0) {
                    EmptyView()
                } currentValueLabel: {
                    content(maxWidth: 44)
                }
                .gaugeStyle(.accessoryCircularCapacity)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    content(maxWidth: 52)
                }
            }
        }
        .widgetAccentable()
        .widgetURL(URL(string: model.deepLinkUrl))
    }
}

struct LockScreenInlineSwiftUIView: View {
    let model: LockScreenInlineViewModel

    var body: some View {
        Group {
            if let symbol = model.icon.systemName {
                Label(model.text, systemImage: symbol)
            } else {
                Text(model.text)
            }
        }
        .widgetURL(URL(string: model.deepLinkUrl))
    }
}

struct ScheduleWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: ScheduleWidgetEntry
    /// Kiểu 4x2 cố định theo loại widget ("month_today" / "three_days"); nil = theo cài đặt trong app.
    var mediumLayout: String? = nil

    var body: some View {
        if isAccessoryFamily {
            accessoryContentView
                .containerBackgroundClearIfSupported()
        } else {
            homeContentView
                .widgetBackgroundAdaptive(isGlass: entry.isGlass, bgColorHex: entry.bgColorHex, bgOpacity: entry.bgOpacity)
        }
    }

    private var isAccessoryFamily: Bool {
        if #available(iOSApplicationExtension 16.0, *) {
            return family == .accessoryRectangular || family == .accessoryCircular || family == .accessoryInline
        }
        return false
    }

    @ViewBuilder
    private var accessoryContentView: some View {
        switch family {
        case .accessoryRectangular:
            LockScreenRectangularSwiftUIView(model: entry.lockScreenRectangular)
        case .accessoryCircular:
            LockScreenCircularSwiftUIView(model: entry.lockScreenCircular)
        case .accessoryInline:
            LockScreenInlineSwiftUIView(model: entry.lockScreenInline)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var homeContentView: some View {
        switch family {
        case .systemSmall:
            // 2x2 Hôm nay View (SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Mục 3.1)
            Today2x2SwiftUIView(viewModel: entry.today2x2)

        case .systemMedium:
            if (mediumLayout ?? entry.layoutMode) == "month_today" {
                MonthToday4x2SwiftUIView(viewModel: entry.monthToday4x2)
            } else {
                ThreeDays4x2SwiftUIView(viewModel: entry.threeDays4x2)
            }

        case .systemLarge:
            // 4x4 Weekly Widget theo SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Bước 5
            Weekly4x4SwiftUIView(viewModel: entry.weekly4x4)

        default:
            // systemMedium (4x2 Timeline Minimalist Layout)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Capsule()
                        .fill(Color(hex: entry.accentColorHex) ?? .blue)
                        .frame(width: 3, height: 14)
                    Text(entry.title.isEmpty ? "LỊCH HỌC" : entry.title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    if !entry.subtitle.isEmpty {
                        Text(entry.subtitle)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.gray)
                    }
                }

                Divider()
                    .background(Color.white.opacity(0.2))

                if !entry.isLoggedIn {
                    Spacer()
                    HStack {
                        Spacer()
                        Text("Trạm Kiến • Vui lòng đăng nhập")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gray)
                        Spacer()
                    }
                    Spacer()
                } else {
                    let displayClasses = entry.todayClasses.isEmpty
                        ? (entry.courseName.isEmpty ? [] : [ClassItemPayload(courseName: entry.courseName, classCode: entry.classCode, timeSlot: entry.timeSlot, room: entry.room, teacher: "", isCurrentOrNext: true, isFinished: false, isExam: false)])
                        : entry.todayClasses

                    let allFinished = !displayClasses.isEmpty && displayClasses.allSatisfy { $0.isFinished == true }

                    if displayClasses.isEmpty {
                        Spacer()
                        Text("Hôm nay nghỉ")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gray)
                        Spacer()
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(displayClasses.prefix(2).enumerated()), id: \.offset) { _, c in
                                let isExam = (c.isExam == true || c.courseName.hasPrefix("[THI]"))
                                let accent = Color(hex: entry.accentColorHex) ?? .blue
                                HStack(alignment: .center, spacing: 8) {
                                    // Cột trái: Giờ bắt đầu & Giờ kết thúc
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(formatStartTime(c.timeSlot))
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundColor(accent)
                                            .lineLimit(1)
                                        Text(extractEndTime(c.timeSlot))
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundColor(Color(hex: entry.secondaryColorHex) ?? .gray)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 44, alignment: .leading)

                                    // Trục Timeline: Capsule indicator màu Accent (hoặc đỏ nếu là thi)
                                    Capsule()
                                        .fill(c.isExam == true ? Color.red : (Color(hex: entry.accentColorHex) ?? .blue))
                                        .opacity(1.0)
                                        .frame(width: 3, height: 28)

                                    // Cột phải: Tên môn học + 1 hàng thông tin phụ trợ duy nhất
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.courseName)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(isExam ? .red : .white)
                                            .lineLimit(1)

                                        HStack(spacing: 4) {
                                            if !c.room.isEmpty && c.room != "-" {
                                                Text(c.room)
                                                    .font(.system(size: 9.5, weight: .medium))
                                                    .foregroundColor(Color(hex: entry.secondaryColorHex) ?? .gray)
                                                    .lineLimit(1)
                                            }
                                            if entry.showTeacher && !c.teacher.isEmpty {
                                                Text("• \(c.teacher)")
                                                    .font(.system(size: 9.5, weight: .medium))
                                                    .foregroundColor(Color(hex: entry.secondaryColorHex) ?? .gray)
                                                    .lineLimit(1)
                                            }
                                            if entry.showClassCode && !c.classCode.isEmpty {
                                                Text("• \(c.classCode)")
                                                    .font(.system(size: 9.5, weight: .medium))
                                                    .foregroundColor(Color(hex: entry.secondaryColorHex) ?? .gray)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            Spacer(minLength: 0)
                            if displayClasses.count > 2 {
                                Text("(+\(displayClasses.count - 2) môn nữa)")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundColor(Color(hex: entry.accentColorHex) ?? .blue)
                            }
                        }
                    }
                }
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private var backgroundView: some View {
        if entry.isGlass {
            Rectangle()
                .fill(.ultraThinMaterial)
        } else {
            Color(hex: entry.bgColorHex)?.opacity(entry.bgOpacity) ?? Color.black.opacity(entry.bgOpacity)
        }
    }
}

// MARK: - Subviews for Weekly Grid (4x4)

struct DayGridCellView: View {
    let day: DaySchedulePayload
    let accentColor: Color
    var showTeacher: Bool = false
    var primaryColor: Color = .white
    var secondaryColor: Color = .gray
    var isTransparent: Bool = false

    func themed(primary: Color, secondary: Color, isTransparent: Bool) -> DayGridCellView {
        var copy = self
        copy.primaryColor = primary
        copy.secondaryColor = secondary
        copy.isTransparent = isTransparent
        return copy
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                Text("\(day.weekdayStr) \(day.dateStr)")
                    .font(.system(size: 9.5, weight: day.isToday ? .heavy : .bold))
                    .foregroundColor(day.isToday ? accentColor : secondaryColor)
                if day.isToday {
                    Text("HÔM NAY")
                        .font(.system(size: 6.5, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 0.5)
                        .background(accentColor)
                        .cornerRadius(2.5)
                }
                Spacer()
            }

            if day.classes.isEmpty {
                Text("Không có lịch")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundColor(secondaryColor.opacity(0.8))
                    .lineLimit(1)
            } else {
                let firstClass = day.classes[0]
                let isExam1 = (firstClass.isExam == true || firstClass.courseName.hasPrefix("[THI]"))
                let isFinished1 = firstClass.isFinished == true
                Text(firstClass.courseName)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(isExam1 ? .red : (isFinished1 ? secondaryColor.opacity(0.7) : primaryColor))
                    .lineLimit(1)

                let firstDetails = [
                    firstClass.timeSlot,
                    firstClass.room,
                    (showTeacher && !firstClass.teacher.isEmpty) ? firstClass.teacher : nil
                ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")

                Text(firstDetails)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundColor(secondaryColor)
                    .lineLimit(1)

                if day.classes.count >= 2 {
                    let secondClass = day.classes[1]
                    let isExam2 = (secondClass.isExam == true || secondClass.courseName.hasPrefix("[THI]"))
                    let isFinished2 = secondClass.isFinished == true
                    Text(secondClass.courseName)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(isExam2 ? .red : (isFinished2 ? secondaryColor.opacity(0.7) : primaryColor))
                        .lineLimit(1)

                    if showTeacher && !secondClass.teacher.isEmpty {
                        let secondDetails = [
                            secondClass.timeSlot,
                            secondClass.room,
                            secondClass.teacher
                        ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")
                        Text(secondDetails)
                            .font(.system(size: 8, weight: .medium))
                            .foregroundColor(secondaryColor)
                            .lineLimit(1)
                    }
                }

                if day.classes.count >= 3 {
                    Text("(+\(day.classes.count - 2) môn nữa)")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundColor(accentColor)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(day.isToday ? accentColor.opacity(0.16) : (isTransparent ? Color.clear : Color.white.opacity(0.05)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(day.isToday ? accentColor.opacity(0.85) : (isTransparent ? Color.clear : Color.white.opacity(0.08)), lineWidth: day.isToday ? 1.0 : (isTransparent ? 0 : 0.5))
        )
    }
}

struct WeeklySummaryCellView: View {
    let days: [DaySchedulePayload]
    let accentColor: Color
    var primaryColor: Color = .white
    var secondaryColor: Color = .gray

    func themed(primary: Color, secondary: Color) -> WeeklySummaryCellView {
        var copy = self
        copy.primaryColor = primary
        copy.secondaryColor = secondary
        return copy
    }

    var totalClasses: Int {
        days.flatMap { $0.classes }.filter { !($0.isExam == true || $0.courseName.hasPrefix("[THI]")) }.count
    }

    var totalExams: Int {
        days.flatMap { $0.classes }.filter { $0.isExam == true || $0.courseName.hasPrefix("[THI]") }.count
    }

    var emptyDays: Int {
        days.filter { $0.classes.isEmpty }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("TỔNG KẾT TUẦN")
                .font(.system(size: 9.5, weight: .heavy))
                .foregroundColor(accentColor)

            Text("\(totalClasses) buổi học • \(totalExams) buổi thi")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(primaryColor)
                .lineLimit(1)

            Text("\(emptyDays) ngày trống")
                .font(.system(size: 8.5, weight: .medium))
                .foregroundColor(secondaryColor)

            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(accentColor.opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(accentColor.opacity(0.5), lineWidth: 0.8)
        )
    }
}

extension Color {
    init?(hex: String) {
        var cleanHex = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        if cleanHex.count == 6 {
            cleanHex = "FF" + cleanHex
        }
        guard let val = UInt64(cleanHex, radix: 16) else { return nil }
        let a = Double((val >> 24) & 0xff) / 255.0
        let r = Double((val >> 16) & 0xff) / 255.0
        let g = Double((val >> 8) & 0xff) / 255.0
        let b = Double(val & 0xff) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

// MARK: - iOS 17+ Widget Background & Content Margins Parity (SPEC-WIDGET-CORNER-RESIZE-01)

extension View {
    @ViewBuilder
    func widgetBackgroundAdaptive(isGlass: Bool, bgColorHex: String, bgOpacity: Double) -> some View {
        if #available(iOSApplicationExtension 17.0, iOS 17.0, *) {
            containerBackground(for: .widget) {
                if isGlass {
                    Rectangle().fill(.ultraThinMaterial)
                } else {
                    Color(hex: bgColorHex)?.opacity(bgOpacity) ?? Color.black.opacity(bgOpacity)
                }
            }
        } else {
            background(
                Group {
                    if isGlass {
                        Rectangle().fill(.ultraThinMaterial)
                    } else {
                        Color(hex: bgColorHex)?.opacity(bgOpacity) ?? Color.black.opacity(bgOpacity)
                    }
                }
            )
        }
    }

    @ViewBuilder
    func containerBackgroundClearIfSupported() -> some View {
        if #available(iOSApplicationExtension 17.0, iOS 17.0, *) {
            self.containerBackground(.clear, for: .widget)
        } else {
            self
        }
    }
}

extension WidgetConfiguration {
    func disableContentMarginsIfNeeded() -> some WidgetConfiguration {
        if #available(iOSApplicationExtension 17.0, macOS 14.0, watchOS 10.0, *) {
            return self.contentMarginsDisabled()
        } else {
            return self
        }
    }
}

// MARK: - Widget Definition

struct ScheduleWidget: Widget {
    let kind: String = "ScheduleWidgetKit"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleTimelineProvider()) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .disableContentMarginsIfNeeded()
        .configurationDisplayName("Lịch học Trạm Kiến")
        .description("Xem lịch học HAU nhanh trên màn hình chính và màn hình khóa.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
    }
}

// MARK: - Dedicated Widgets & TramKienWidgetBundle (SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01)

struct TramKienTodayWidget: Widget {
    let kind: String = "TramKienTodayWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleTimelineProvider(variant: .today)) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .disableContentMarginsIfNeeded()
        .configurationDisplayName("Hôm nay (2x2)")
        .description("Xem ca học, ca thi hôm nay và tiến độ hiện tại.")
        .supportedFamilies([.systemSmall])
    }
}

struct TramKienMonthWidget: Widget {
    let kind: String = "TramKienMonthWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleTimelineProvider(variant: .month)) { entry in
            ScheduleWidgetView(entry: entry, mediumLayout: "month_today")
        }
        .disableContentMarginsIfNeeded()
        .configurationDisplayName("Tháng + Hôm nay (4x2)")
        .description("Lưới tháng trực quan kết hợp chi tiết hôm nay.")
        .supportedFamilies([.systemMedium])
    }
}

struct TramKienThreeDayWidget: Widget {
    let kind: String = "TramKienThreeDayWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleTimelineProvider(variant: .threeDays)) { entry in
            ScheduleWidgetView(entry: entry, mediumLayout: "three_days")
        }
        .disableContentMarginsIfNeeded()
        .configurationDisplayName("3 Ngày (4x2)")
        .description("Lịch học 3 ngày tới: hôm nay, mai và ngày kia.")
        .supportedFamilies([.systemMedium])
    }
}

struct TramKienWeekWidget: Widget {
    let kind: String = "TramKienWeekWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleTimelineProvider(variant: .week)) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .disableContentMarginsIfNeeded()
        .configurationDisplayName("Tuần (4x4)")
        .description("Toàn cảnh lịch học cả tuần với danh sách chi tiết.")
        .supportedFamilies([.systemLarge])
    }
}

struct TramKienLockWidget: Widget {
    let kind: String = "TramKienLockWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleTimelineProvider(variant: .lock)) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .configurationDisplayName("Màn hình khóa")
        .description("Xem nhanh môn học trên màn hình khóa (iOS 16+).")
        .supportedFamilies([
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
    }
}

@main
struct TramKienWidgetBundle: WidgetBundle {
    var body: some Widget {
        TramKienTodayWidget()
        TramKienThreeDayWidget()
        TramKienMonthWidget()
        TramKienWeekWidget()
        TramKienLockWidget()
    }
}

