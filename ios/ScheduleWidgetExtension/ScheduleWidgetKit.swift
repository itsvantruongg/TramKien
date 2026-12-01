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
}

struct SnapshotPayload: Codable {
    let version: Int
    let generatedAt: Int64
    let tz: String?
    let sessions: [SnapshotSessionPayload]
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
}

struct MonthTodayCardItemPayload: Identifiable {
    let id: Int
    let timeRoomLine: String
    let displayTitle: String
    let isExam: Bool
    let isCurrent: Bool
    let colorIndex: Int
    let deepLink: String
}

struct MonthToday4x2ViewModel {
    let monthTitle: String
    let weekdayHeaders: [String]
    let cells: [MonthGridDayPayload?]
    let headerLeft: String
    let headerRight: String
    let visibleCards: [MonthTodayCardItemPayload]
    let overflowLabel: String?
    let pastCountLabel: String?
    let emptyTitle: String?
    let emptySubtitle: String?

    static func placeholder() -> MonthToday4x2ViewModel {
        MonthToday4x2ViewModel(
            monthTitle: "Tháng --/----",
            weekdayHeaders: ["T2", "T3", "T4", "T5", "T6", "T7", "CN"],
            cells: Array(repeating: nil, count: 42),
            headerLeft: "Hôm nay",
            headerRight: "0 môn",
            visibleCards: [],
            overflowLabel: nil,
            pastCountLabel: nil,
            emptyTitle: "Đăng nhập để xem lịch",
            emptySubtitle: ""
        )
    }
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: Bước 4 - Three Days 4x2 Models

struct ThreeDaysCardItemPayload: Identifiable {
    let id: Int
    let timeStr: String
    let roomStr: String
    let timeRoomLine: String
    let shortName: String
    let isExam: Bool
    let isCurrent: Bool
    let colorIndex: Int
    let deepLink: String
}

struct ThreeDaysColumnPayload: Identifiable {
    var id: String { dateIso }
    let dateIso: String
    let title: String
    let isToday: Bool
    let visibleCards: [ThreeDaysCardItemPayload]
    let hiddenCount: Int
    let badgeText: String?
    let isEmpty: Bool
    let emptyText: String
    let deepLink: String
    let footerText: String?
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
    let candidateKeys = [
        "widget_schedule_snapshot",
        "flutter.widget_schedule_snapshot"
    ]
    for key in candidateKeys {
        if let jsonStr = sharedDefaults?.string(forKey: key) ?? UserDefaults.standard.string(forKey: key),
           let data = jsonStr.data(using: .utf8),
           let payload = try? JSONDecoder().decode(SnapshotPayload.self, from: data),
           payload.version == 1 {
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
           payload.version == 1 {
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

func evaluateMonthToday4x2(snapshot: SnapshotPayload?, at date: Date, monthOffset: Int = 0) -> MonthToday4x2ViewModel {
    var calendar = Calendar(identifier: .gregorian)
    if let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
        calendar.timeZone = tz
    }

    let timeFormatter = DateFormatter()
    timeFormatter.dateFormat = "HH:mm"
    timeFormatter.timeZone = calendar.timeZone

    let ddMmFormatter = DateFormatter()
    ddMmFormatter.dateFormat = "dd/MM"
    ddMmFormatter.timeZone = calendar.timeZone

    let isoFormatter = DateFormatter()
    isoFormatter.dateFormat = "yyyy-MM-dd"
    isoFormatter.timeZone = calendar.timeZone

    let targetDate = calendar.date(byAdding: .month, value: monthOffset, to: date) ?? date
    let targetYear = calendar.component(.year, from: targetDate)
    let targetMonth = calendar.component(.month, from: targetDate)
    let monthTitle = "Tháng \(targetMonth)/\(targetYear)"

    var startOfMonthComponents = DateComponents()
    startOfMonthComponents.year = targetYear
    startOfMonthComponents.month = targetMonth
    startOfMonthComponents.day = 1
    let startOfMonth = calendar.date(from: startOfMonthComponents) ?? targetDate

    let firstDayDow = calendar.component(.weekday, from: startOfMonth)
    let emptyLeading = (firstDayDow == 1) ? 6 : (firstDayDow - 2)
    let daysInMonth = calendar.range(of: .day, in: .month, for: startOfMonth)?.count ?? 30

    let nowYear = calendar.component(.year, from: date)
    let nowMonth = calendar.component(.month, from: date)
    let nowDay = calendar.component(.day, from: date)

    var cells: [MonthGridDayPayload?] = []
    for idx in 0..<42 {
        if idx < emptyLeading || idx >= emptyLeading + daysInMonth {
            cells.append(nil)
        } else {
            let d = idx - emptyLeading + 1
            let isToday = (targetYear == nowYear && targetMonth == nowMonth && d == nowDay)
            let dateIso = String(format: "%04d-%02d-%02d", targetYear, targetMonth, d)

            var hasExam = false
            var hasClasses = false
            if let snapshot = snapshot, snapshot.version == 1 {
                for s in snapshot.sessions {
                    let sDate = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
                    if calendar.component(.year, from: sDate) == targetYear &&
                       calendar.component(.month, from: sDate) == targetMonth &&
                       calendar.component(.day, from: sDate) == d {
                        if s.kind == "exam" {
                            hasExam = true
                        } else {
                            hasClasses = true
                        }
                    }
                }
            }

            cells.append(MonthGridDayPayload(
                dateIso: dateIso,
                day: d,
                month: targetMonth,
                year: targetYear,
                isToday: isToday,
                hasClasses: hasClasses,
                hasExam: hasExam,
                deepLink: "tramkien://schedule?date=\(dateIso)"
            ))
        }
    }

    let weekdayNum = calendar.component(.weekday, from: date)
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
    let ddMmStr = ddMmFormatter.string(from: date)
    let headerLeft = "\(weekdayStr), \(ddMmStr)"
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)

    guard let snapshot = snapshot, snapshot.version == 1 else {
        return MonthToday4x2ViewModel(
            monthTitle: monthTitle,
            weekdayHeaders: ["T2", "T3", "T4", "T5", "T6", "T7", "CN"],
            cells: cells,
            headerLeft: headerLeft,
            headerRight: "0 môn",
            visibleCards: [],
            overflowLabel: nil,
            pastCountLabel: nil,
            emptyTitle: "Đăng nhập để xem lịch",
            emptySubtitle: ""
        )
    }

    let todaySessions = snapshot.sessions.filter {
        calendar.isDate(Date(timeIntervalSince1970: Double($0.startMs) / 1000.0), inSameDayAs: date)
    }
    let totalCount = todaySessions.count
    let headerRight = "\(totalCount) môn"

    let remainingSessions = todaySessions.filter { $0.endMs > nowMs }.sorted { $0.startMs < $1.startMs }

    if remainingSessions.isEmpty {
        let deadlineMs = nowMs + 7 * 86400 * 1000
        let futureSessions = snapshot.sessions.filter { $0.startMs > nowMs && $0.startMs <= deadlineMs }.sorted { $0.startMs < $1.startMs }

        let nextPreview: String
        if let next = futureSessions.first {
            let nextDate = Date(timeIntervalSince1970: Double(next.startMs) / 1000.0)
            let nWkNum = calendar.component(.weekday, from: nextDate)
            let nWkStr: String
            switch nWkNum {
            case 2: nWkStr = "T2"
            case 3: nWkStr = "T3"
            case 4: nWkStr = "T4"
            case 5: nWkStr = "T5"
            case 6: nWkStr = "T6"
            case 7: nWkStr = "T7"
            default: nWkStr = "CN"
            }
            let timeStr = timeFormatter.string(from: nextDate)
            let roomStr = simplifyRoomSwift(next.room)
            let roomPart = roomStr.isEmpty ? "" : " · \(roomStr)"
            let nameStr = next.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            nextPreview = "Sắp tới: \(nWkStr) \(timeStr)\(roomPart)\n\(nameStr)"
        } else {
            nextPreview = "Không có lịch sắp tới"
        }

        let emptyTitle = todaySessions.isEmpty ? "Hôm nay không có lịch" : "Hôm nay đã xong \(totalCount) môn"

        return MonthToday4x2ViewModel(
            monthTitle: monthTitle,
            weekdayHeaders: ["T2", "T3", "T4", "T5", "T6", "T7", "CN"],
            cells: cells,
            headerLeft: headerLeft,
            headerRight: headerRight,
            visibleCards: [],
            overflowLabel: nil,
            pastCountLabel: nil,
            emptyTitle: emptyTitle,
            emptySubtitle: nextPreview
        )
    }

    // ƯU TIÊN LỊCH THI (AC-11)
    let exams = remainingSessions.filter { $0.kind == "exam" }
    let classes = remainingSessions.filter { $0.kind != "exam" }

    var chosen: [SnapshotSessionPayload] = []
    if exams.count >= 3 {
        chosen = Array(exams.prefix(3))
    } else if exams.count == 2 {
        chosen = Array(exams.prefix(2))
        if let firstClass = classes.first {
            chosen.append(firstClass)
        }
        chosen.sort { $0.startMs < $1.startMs }
    } else if exams.count == 1 {
        chosen = [exams[0]] + Array(classes.prefix(2))
        chosen.sort { $0.startMs < $1.startMs }
    } else {
        chosen = Array(classes.prefix(3))
    }

    // Chọn DUY NHẤT 1 ca đang diễn ra (Single Active Session Arbiter)
    let activeSession = chosen
        .filter { $0.startMs <= nowMs && nowMs < $0.endMs }
        .sorted { ($0.kind == "exam" ? 0 : 1, $0.startMs) < ($1.kind == "exam" ? 0 : 1, $1.startMs) }
        .first

    let visibleCards: [MonthTodayCardItemPayload] = chosen.map { s in
        let isExam = s.kind == "exam"
        let isCurrent = (activeSession?.id == s.id)
        let startDate = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
        let startStr = timeFormatter.string(from: startDate)
        let roomStr = s.room.isEmpty ? "Chưa có phòng" : s.room
        let timeRoom = isExam ? "\(startStr) · \(roomStr) · Thi" : "\(startStr) · \(roomStr)"
        let displayTitle = truncatePreserveSuffixSwift(s.subject, maxLength: 36)
        let sIso = isoFormatter.string(from: startDate)
        let deepLink = "tramkien://schedule?date=\(sIso)&sessionId=\(s.id)"

        return MonthTodayCardItemPayload(
            id: s.id,
            timeRoomLine: timeRoom,
            displayTitle: displayTitle,
            isExam: isExam,
            isCurrent: isCurrent,
            colorIndex: s.color,
            deepLink: deepLink
        )
    }

    let overflow = remainingSessions.count - chosen.count
    let pastCount = todaySessions.count - remainingSessions.count
    let overflowLabel: String?
    if overflow > 0 {
        let overflowSessions = Array(remainingSessions.dropFirst(chosen.count))
        if let nextS = overflowSessions.first {
            let nDate = Date(timeIntervalSince1970: Double(nextS.startMs) / 1000.0)
            let nTime = timeFormatter.string(from: nDate)
            overflowLabel = "+\(overflow) môn nữa lúc \(nTime)"
        } else {
            overflowLabel = "+\(overflow) môn nữa"
        }
    } else {
        overflowLabel = nil
    }

    let pastCountLabel: String? = (pastCount > 0) ? "\(pastCount) môn đã xong" : nil

    return MonthToday4x2ViewModel(
        monthTitle: monthTitle,
        weekdayHeaders: ["T2", "T3", "T4", "T5", "T6", "T7", "CN"],
        cells: cells,
        headerLeft: headerLeft,
        headerRight: headerRight,
        visibleCards: visibleCards,
        overflowLabel: overflowLabel,
        pastCountLabel: pastCountLabel,
        emptyTitle: nil,
        emptySubtitle: nil
    )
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

func evaluateThreeDays4x2(snapshot: SnapshotPayload?, at date: Date) -> ThreeDays4x2ViewModel {
    guard let snapshot = snapshot, snapshot.version == 1 else {
        return ThreeDays4x2ViewModel.placeholder()
    }

    var vnCalendar = Calendar(identifier: .gregorian)
    if let vnTz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
        vnCalendar.timeZone = vnTz
    }

    let nowMs = Int64(date.timeIntervalSince1970 * 1000)

    let timeFormatter = DateFormatter()
    timeFormatter.dateFormat = "HH:mm"
    if let vnTz = TimeZone(identifier: "Asia/Ho_Chi_Minh") {
        timeFormatter.timeZone = vnTz
    }

    let weekdayNames = ["", "CN", "T2", "T3", "T4", "T5", "T6", "T7"]

    var columns: [ThreeDaysColumnPayload] = []

    for colIdx in 0..<3 {
        guard let colDate = vnCalendar.date(byAdding: .day, value: colIdx, to: date) else { continue }
        let year = vnCalendar.component(.year, from: colDate)
        let month = vnCalendar.component(.month, from: colDate)
        let day = vnCalendar.component(.day, from: colDate)
        let weekdayInt = vnCalendar.component(.weekday, from: colDate)

        let isToday = (colIdx == 0)
        let dayStr = String(format: "%02d", day)
        let monthStr = String(format: "%02d", month)
        let title: String
        if isToday {
            title = "Hôm nay \(dayStr)/\(monthStr)"
        } else {
            let wkStr = (weekdayInt >= 1 && weekdayInt <= 7) ? weekdayNames[weekdayInt] : "T2"
            title = "\(wkStr) · \(dayStr)/\(monthStr)"
        }

        let dateIso = String(format: "%04d-%02d-%02d", year, month, day)

        let daySessions = snapshot.sessions.filter { s in
            let sDate = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
            let sYear = vnCalendar.component(.year, from: sDate)
            let sMonth = vnCalendar.component(.month, from: sDate)
            let sDay = vnCalendar.component(.day, from: sDate)
            return sYear == year && sMonth == month && sDay == day
        }.sorted { $0.startMs < $1.startMs }

        let remainingSessions: [SnapshotSessionPayload]
        if isToday {
            remainingSessions = daySessions.filter { $0.endMs > nowMs }
        } else {
            remainingSessions = daySessions
        }

        let exams = remainingSessions.filter { $0.kind == "exam" }
        let classes = remainingSessions.filter { $0.kind != "exam" }

        // Tối đa 3 thẻ/cột để vừa chiều cao widget 4x2 (4 thẻ làm tràn, mất dòng tiêu đề ngày);
        // ưu tiên ca thi, phần còn lại hiện qua nhãn "+N".
        let maxCards = 3
        let chosenExams = Array(exams.prefix(maxCards))
        let chosen = (chosenExams + Array(classes.prefix(maxCards - chosenExams.count)))
            .sorted { $0.startMs < $1.startMs }

        let hiddenCount = remainingSessions.count - chosen.count
        let badgeText = hiddenCount > 0 ? "+\(hiddenCount)" : nil

        let activeSession = isToday ? chosen
            .filter { $0.startMs <= nowMs && nowMs < $0.endMs }
            .sorted { ($0.kind == "exam" ? 0 : 1, $0.startMs) < ($1.kind == "exam" ? 0 : 1, $1.startMs) }
            .first : nil

        let isAdaptiveMode = (chosen.count <= 2)
        let visibleCards = chosen.map { s -> ThreeDaysCardItemPayload in
            let isExam = s.kind == "exam"
            let isCurrent = isToday && (activeSession?.id == s.id)
            let sStartDate = Date(timeIntervalSince1970: Double(s.startMs) / 1000.0)
            let timeStr = timeFormatter.string(from: sStartDate)
            let roomStr = simplifyRoomSwift(s.room)
            let timeRoomLine = roomStr.isEmpty ? timeStr : "\(timeStr) · \(roomStr)"

            let shortName: String
            if isAdaptiveMode {
                // Adaptive Card (1-2 môn): Ưu tiên hiển thị tên môn đầy đủ (tối đa 48 ký tự ngắt 2 dòng)
                let rawName = s.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                let titleWithExam = isExam ? "Thi \(rawName)" : rawName
                shortName = truncatePreserveSuffixSwift(titleWithExam, maxLength: 48)
            } else {
                // Compact Card (3-4 môn): Dùng tên viết tắt siêu gọn 1 dòng (tối đa 24 ký tự)
                let rawShort = (s.short ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let rawName = rawShort.isEmpty ? s.subject : rawShort
                let titleWithExam = isExam ? "Thi \(rawName)" : rawName
                shortName = truncatePreserveSuffixSwift(titleWithExam, maxLength: 24)
            }

            let deepLink = "tramkien://schedule?date=\(dateIso)&sessionId=\(s.id)"

            return ThreeDaysCardItemPayload(
                id: s.id,
                timeStr: timeStr,
                roomStr: roomStr,
                timeRoomLine: timeRoomLine,
                shortName: shortName,
                isExam: isExam,
                isCurrent: isCurrent,
                colorIndex: s.color,
                deepLink: deepLink
            )
        }

        let emptyText: String
        if isToday {
            if !daySessions.isEmpty {
                emptyText = "Đã xong lịch hôm nay 🎉\nChúc bạn buổi tối vui vẻ"
            } else {
                emptyText = "Hôm nay không có lịch 🎉\nChúc bạn ngày tốt lành!"
            }
        } else {
            emptyText = "Trống"
        }

        let pastCount = isToday ? daySessions.filter { $0.endMs <= nowMs }.count : 0
        let lastSession = daySessions.last
        let lastTimeStr: String = {
            if let last = lastSession {
                let d = Date(timeIntervalSince1970: Double(last.endMs) / 1000.0)
                return timeFormatter.string(from: d)
            }
            return ""
        }()

        let footerText: String? = daySessions.isEmpty ? nil : (
            isToday
                ? (pastCount > 0 ? "\(pastCount) môn đã xong" : "Tổng \(daySessions.count) môn")
                : "Tổng \(daySessions.count) môn"
        )

        columns.append(ThreeDaysColumnPayload(
            dateIso: dateIso,
            title: title,
            isToday: isToday,
            visibleCards: visibleCards,
            hiddenCount: max(0, hiddenCount),
            badgeText: badgeText,
            isEmpty: visibleCards.isEmpty,
            emptyText: emptyText,
            deepLink: "tramkien://schedule?date=\(dateIso)",
            footerText: footerText
        ))
    }

    return ThreeDays4x2ViewModel(
        hasSnapshot: true,
        authMessage: nil,
        columns: columns
    )
}

// MARK: - Weekly (4x4) Models (SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Bước 5)

struct WeeklyDayStripPayload {
    let weekday: String
    let dateText: String
    let countText: String
    let count: Int
    let isToday: Bool
    let isPastDay: Bool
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
            isPastDay: dTimeMs < startOfTodayMs
        ))
    }

    // Danh sách đầy đủ cả tuần (tiêu đề ngày, tiết, các ngày trống gộp lại), rồi chia trang
    // theo chiều cao widget lớn. Trước đây chỉ lấy 8 tiết đầu theo thứ tự ngày nên tiết đã qua
    // đầu tuần chiếm chỗ, hôm nay bị ẩn, và nội dung tràn làm mất dải ngày phía trên.
    var allItems: [WeeklyScheduleListItemPayload] = []
    var itemDays: [Int] = []
    var dayHeaders: [Int: WeeklyDayGroupPayload] = [:]
    var emptyStart = -1

    func flushEmpty(_ currentIdx: Int) {
        if emptyStart != -1 {
            let startIdx = emptyStart
            let endIdx = currentIdx - 1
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
                deepLink: "tramkien://schedule?date=\(dateIso)&sessionId=\(s.id)"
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

    var pages: [[WeeklyScheduleListItemPayload]] = []
    var pageFirstItemIndex: [Int] = []
    var current: [WeeklyScheduleListItemPayload] = []
    var used = 0
    for (idx, item) in allItems.enumerated() {
        let cost = itemCost(item)
        if !current.isEmpty && used + cost > pageBudget {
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
    func isUpcomingSession(_ item: WeeklyScheduleListItemPayload) -> Bool {
        if case .session(let s) = item { return !s.isPast }
        return false
    }
    var defaultPage = pages.count - 1
    if weekOffset == 0, !allItems.isEmpty {
        let todayIdx = daysFromMonday
        if let i = allItems.indices.first(where: { itemDays[$0] == todayIdx && isUpcomingSession(allItems[$0]) })
            ?? allItems.indices.first(where: { itemDays[$0] >= todayIdx }) {
            defaultPage = pageOf(i)
        }
    } else if let i = allItems.firstIndex(where: isUpcomingSession) {
        defaultPage = pageOf(i)
    }
    let pageIndex = min(max(defaultPage + pageOffset, 0), pages.count - 1)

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
        defaultPageIndex: defaultPage
    )
}

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01 Bước 6: Lock Screen Models

struct LockScreenRectangularViewModel {
    let line1: String
    let line2: String
    let line3: String?
    let isExam: Bool
    let endEstimated: Bool
    let deepLinkUrl: String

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

    static func placeholder() -> LockScreenInlineViewModel {
        LockScreenInlineViewModel(
            text: "Đăng nhập để xem lịch",
            deepLinkUrl: "tramkien://schedule"
        )
    }
}

func evaluateLockScreenRectangular(snapshot: SnapshotPayload?, at date: Date) -> LockScreenRectangularViewModel {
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
    let fallbackDeepLink = "tramkien://schedule?date=\(todayIso)"
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)

    guard let snapshot = snapshot, snapshot.version == 1 else {
        return LockScreenRectangularViewModel.placeholder()
    }

    func isSameDay(_ epochMs: Int64, targetDate: Date) -> Bool {
        let d = Date(timeIntervalSince1970: Double(epochMs) / 1000.0)
        return calendar.isDate(d, inSameDayAs: targetDate)
    }

    let sessions = snapshot.sessions
    let todaySessions = sessions.filter { isSameDay($0.startMs, targetDate: date) }

    // 1. Môn đang diễn ra (current)
    let activeSessions = todaySessions.filter { $0.startMs <= nowMs && nowMs < $0.endMs }
    if !activeSessions.isEmpty {
        let sorted = activeSessions.sorted { a, b in
            if a.kind == "exam" && b.kind != "exam" { return true }
            if b.kind == "exam" && a.kind != "exam" { return false }
            return a.startMs < b.startMs
        }
        let active = sorted.first!
        let isExam = active.kind == "exam"
        let isEndEstimated = active.endEstimated == true
        let timeStr = timeFormatter.string(from: Date(timeIntervalSince1970: Double(active.startMs) / 1000.0))
        let line1 = isExam ? "Đang thi · \(timeStr)" : "Đang học · \(timeStr)"
        let title = (active.short?.isEmpty == false) ? active.short! : truncatePreserveSuffixSwift(active.subject, maxLength: 24)
        let line2 = title

        var line3: String? = nil
        if isExam && isEndEstimated {
            line3 = nil
        } else {
            let remaining = max(0, Int((active.endMs - nowMs) / 60000))
            let room = simplifyRoomSwift(active.room)
            line3 = room.isEmpty ? "còn \(remaining) phút" : "\(room) · còn \(remaining) phút"
        }

        let sessionDateIso = isoFormatter.string(from: Date(timeIntervalSince1970: Double(active.startMs) / 1000.0))
        return LockScreenRectangularViewModel(
            line1: line1,
            line2: line2,
            line3: line3,
            isExam: isExam,
            endEstimated: isEndEstimated,
            deepLinkUrl: "tramkien://schedule?date=\(sessionDateIso)&sessionId=\(active.id)"
        )
    }

    // 2. Môn sắp tới trong ngày (upcoming)
    let upcomingExams = todaySessions.filter { $0.kind == "exam" && $0.startMs > nowMs }
        .sorted { $0.startMs < $1.startMs }
    let upcomingClasses = todaySessions.filter { $0.kind == "class" && $0.startMs > nowMs }
        .sorted { $0.startMs < $1.startMs }

    let nextSession: SnapshotSessionPayload? = upcomingExams.first ?? upcomingClasses.first

    if let next = nextSession {
        let isExam = next.kind == "exam"
        let timeStr = timeFormatter.string(from: Date(timeIntervalSince1970: Double(next.startMs) / 1000.0))
        let line1 = "Tiếp theo · \(timeStr)"
        let title = (next.short?.isEmpty == false) ? next.short! : truncatePreserveSuffixSwift(next.subject, maxLength: 24)
        let minutesUntil = max(0, Int((next.startMs - nowMs) / 60000))
        let room = simplifyRoomSwift(next.room)
        let line3 = room.isEmpty ? "còn \(minutesUntil) phút" : "\(room) · còn \(minutesUntil) phút"

        let sessionDateIso = isoFormatter.string(from: Date(timeIntervalSince1970: Double(next.startMs) / 1000.0))
        return LockScreenRectangularViewModel(
            line1: line1,
            line2: title,
            line3: line3,
            isExam: isExam,
            endEstimated: next.endEstimated == true,
            deepLinkUrl: "tramkien://schedule?date=\(sessionDateIso)&sessionId=\(next.id)"
        )
    }

    // 3. Trạng thái trống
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

    let line1 = todaySessions.isEmpty ? "Hôm nay không có lịch" : "Hôm nay đã xong \(todaySessions.count) môn"
    return LockScreenRectangularViewModel(
        line1: line1,
        line2: nextPreviewText,
        line3: nil,
        isExam: false,
        endEstimated: false,
        deepLinkUrl: fallbackDeepLink
    )
}

func evaluateLockScreenCircular(snapshot: SnapshotPayload?, at date: Date) -> LockScreenCircularViewModel {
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
    let fallbackDeepLink = "tramkien://schedule?date=\(todayIso)"
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)

    guard let snapshot = snapshot, snapshot.version == 1 else {
        return LockScreenCircularViewModel.placeholder()
    }

    func isSameDay(_ epochMs: Int64, targetDate: Date) -> Bool {
        let d = Date(timeIntervalSince1970: Double(epochMs) / 1000.0)
        return calendar.isDate(d, inSameDayAs: targetDate)
    }

    let sessions = snapshot.sessions
    let todaySessions = sessions.filter { isSameDay($0.startMs, targetDate: date) }

    // Môn đang diễn ra (current)
    let activeSessions = todaySessions.filter { $0.startMs <= nowMs && nowMs < $0.endMs }
    var progress: Double = 0.0
    var activeSession: SnapshotSessionPayload? = nil

    if !activeSessions.isEmpty {
        let sorted = activeSessions.sorted { a, b in
            if a.kind == "exam" && b.kind != "exam" { return true }
            if b.kind == "exam" && a.kind != "exam" { return false }
            return a.startMs < b.startMs
        }
        let active = sorted.first!
        activeSession = active

        if active.kind == "exam" && active.endEstimated == true {
            progress = 0.0
        } else {
            let total = Double(active.endMs - active.startMs)
            let elapsed = Double(nowMs - active.startMs)
            progress = total > 0 ? min(1.0, max(0.0, elapsed / total)) : 0.0
        }
    }

    // Giờ giữa: môn kế tiếp trong ngày, hoặc môn ngày mai, hoặc "--:--"
    let upcomingToday = todaySessions.filter { $0.startMs > nowMs }.sorted { $0.startMs < $1.startMs }
    let centerText: String

    if let next = upcomingToday.first {
        centerText = timeFormatter.string(from: Date(timeIntervalSince1970: Double(next.startMs) / 1000.0))
    } else {
        let tomorrowDate = calendar.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(86400)
        let tomorrowSessions = sessions.filter { isSameDay($0.startMs, targetDate: tomorrowDate) }
            .sorted { $0.startMs < $1.startMs }
        if let firstTomorrow = tomorrowSessions.first {
            centerText = timeFormatter.string(from: Date(timeIntervalSince1970: Double(firstTomorrow.startMs) / 1000.0))
        } else {
            centerText = "--:--"
        }
    }

    let deepLink: String
    if let a = activeSession {
        let sDateIso = isoFormatter.string(from: Date(timeIntervalSince1970: Double(a.startMs) / 1000.0))
        deepLink = "tramkien://schedule?date=\(sDateIso)&sessionId=\(a.id)"
    } else {
        deepLink = fallbackDeepLink
    }

    return LockScreenCircularViewModel(
        centerText: centerText,
        progress: progress,
        hasActiveSession: activeSession != nil,
        deepLinkUrl: deepLink
    )
}

func evaluateLockScreenInline(snapshot: SnapshotPayload?, at date: Date) -> LockScreenInlineViewModel {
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
    let fallbackDeepLink = "tramkien://schedule?date=\(todayIso)"
    let nowMs = Int64(date.timeIntervalSince1970 * 1000)

    guard let snapshot = snapshot, snapshot.version == 1 else {
        return LockScreenInlineViewModel.placeholder()
    }

    func isSameDay(_ epochMs: Int64, targetDate: Date) -> Bool {
        let d = Date(timeIntervalSince1970: Double(epochMs) / 1000.0)
        return calendar.isDate(d, inSameDayAs: targetDate)
    }

    let sessions = snapshot.sessions
    let todaySessions = sessions.filter { isSameDay($0.startMs, targetDate: date) }

    // 1. Môn đang diễn ra (current)
    let activeSessions = todaySessions.filter { $0.startMs <= nowMs && nowMs < $0.endMs }
    if !activeSessions.isEmpty {
        let sorted = activeSessions.sorted { a, b in
            if a.kind == "exam" && b.kind != "exam" { return true }
            if b.kind == "exam" && a.kind != "exam" { return false }
            return a.startMs < b.startMs
        }
        let active = sorted.first!
        let timeStr = timeFormatter.string(from: Date(timeIntervalSince1970: Double(active.startMs) / 1000.0))
        let short = (active.short?.isEmpty == false) ? active.short! : active.subject
        let room = simplifyRoomSwift(active.room)
        let text = room.isEmpty ? "\(timeStr) \(short)" : "\(timeStr) \(short) · \(room)"
        let sDateIso = isoFormatter.string(from: Date(timeIntervalSince1970: Double(active.startMs) / 1000.0))
        return LockScreenInlineViewModel(
            text: text,
            deepLinkUrl: "tramkien://schedule?date=\(sDateIso)&sessionId=\(active.id)"
        )
    }

    // 2. Môn sắp tới trong ngày
    let upcomingToday = todaySessions.filter { $0.startMs > nowMs }.sorted { $0.startMs < $1.startMs }
    if let next = upcomingToday.first {
        let timeStr = timeFormatter.string(from: Date(timeIntervalSince1970: Double(next.startMs) / 1000.0))
        let short = (next.short?.isEmpty == false) ? next.short! : next.subject
        let room = simplifyRoomSwift(next.room)
        let text = room.isEmpty ? "\(timeStr) \(short)" : "\(timeStr) \(short) · \(room)"
        let sDateIso = isoFormatter.string(from: Date(timeIntervalSince1970: Double(next.startMs) / 1000.0))
        return LockScreenInlineViewModel(
            text: text,
            deepLinkUrl: "tramkien://schedule?date=\(sDateIso)&sessionId=\(next.id)"
        )
    }

    // 3. Không có lịch hôm nay
    return LockScreenInlineViewModel(
        text: "Không có lịch hôm nay",
        deepLinkUrl: fallbackDeepLink
    )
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
            session(1, "class", "Lập trình thiết bị di động", "LTTBDĐ", nowMs - 30 * 60_000, 145, "H.302", 0),
            session(2, "class", "Cơ sở dữ liệu", "CSDL", nowMs + 150 * 60_000, 145, "M.403", 1),
            session(3, "class", "Trí tuệ nhân tạo", "AI", at(1, 6, 55), 145, "M.907", 2),
            session(4, "exam", "Hệ điều hành", "HĐH", at(1, 9, 30), 90, "G.301", 0),
            session(5, "class", "Mạng máy tính", "MMT", at(2, 12, 5), 145, "I.303", 3),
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

            let dayAfterThird = calendar.date(byAdding: .day, value: 3, to: now) ?? now.addingTimeInterval(3 * 86400)
            let reloadDate = calendar.startOfDay(for: dayAfterThird)
            candidateDates.append(reloadDate)

            // Trang lịch tuần do người dùng bấm ◀ ▶ hết hạn sau ttl: thêm mốc để widget tự về trang mặc định
            let pageExpiry = WeeklyPageState.read().setAt.addingTimeInterval(WeeklyPageState.ttl)
            if context.family == .systemLarge && pageExpiry > now {
                candidateDates.append(pageExpiry)
            }

            let sortedDates = Array(Set(candidateDates)).sorted()
            let entries = sortedDates.map { d in
                ScheduleTimelineProvider.buildEntry(
                    snapshot: snapshot, at: d, variant: variant, family: context.family,
                    weeklyPageOffset: WeeklyPageState.offset(at: d)
                )
            }

            completion(Timeline(entries: entries, policy: .after(reloadDate)))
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

struct MonthToday4x2SwiftUIView: View {
    @Environment(\.colorScheme) var colorScheme
    let viewModel: MonthToday4x2ViewModel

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
        let examBg = isDark ? (Color(hex: "#791F1F") ?? Color.red) : (Color(hex: "#FCEBEB") ?? Color.red)
        let accentBorder = isDark ? (Color(hex: "#85B7EB") ?? Color.blue) : (Color(hex: "#378ADD") ?? Color.blue)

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

        HStack(alignment: .top, spacing: 10) {
            // Nửa trái: Lưới tháng
            VStack(alignment: .center, spacing: 2) {
                // Tiêu đề tháng
                HStack {
                    Text(viewModel.monthTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(textPrimary)
                }

                // Hàng thứ
                HStack(spacing: 0) {
                    ForEach(viewModel.weekdayHeaders, id: \.self) { h in
                        Text(h)
                            .font(.system(size: 9.5, weight: .regular))
                            .foregroundColor(textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                }

                // Lưới 6 hàng x 7 cột
                VStack(spacing: 1) {
                    ForEach(0..<6, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { c in
                                let idx = r * 7 + c
                                if idx < viewModel.cells.count, let cell = viewModel.cells[idx] {
                                    Link(destination: URL(string: cell.deepLink)!) {
                                        VStack(spacing: 1) {
                                            if cell.isToday {
                                                Text("\(cell.day)")
                                                    .font(.system(size: 9.5, weight: .semibold))
                                                    .foregroundColor(accentOn)
                                                    .frame(width: 16, height: 16)
                                                    .background(Circle().fill(accentColor))
                                                if cell.hasExam {
                                                    Circle()
                                                        .fill(examColor)
                                                        .frame(width: 3, height: 3)
                                                } else {
                                                    Spacer().frame(height: 3)
                                                }
                                            } else {
                                                Text("\(cell.day)")
                                                    .font(.system(size: 9.5, weight: (cell.hasClasses || cell.hasExam) ? .medium : .regular))
                                                    .foregroundColor((cell.hasClasses || cell.hasExam) ? textPrimary : textSecondary)
                                                    .frame(height: 16)
                                                if cell.hasExam {
                                                    Circle()
                                                        .fill(examColor)
                                                        .frame(width: 3, height: 3)
                                                } else if cell.hasClasses {
                                                    Circle()
                                                        .fill(textSecondary)
                                                        .frame(width: 3, height: 3)
                                                } else {
                                                    Spacer().frame(height: 3)
                                                }
                                            }
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                } else {
                                    VStack(spacing: 1) {
                                        Spacer().frame(height: 16)
                                        Spacer().frame(height: 3)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)

            // Nửa phải: Lịch hôm nay
            VStack(alignment: .leading, spacing: 4) {
                // Header: Thứ, dd/MM và N môn
                HStack {
                    Text(viewModel.headerLeft)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(textPrimary)
                    Spacer()
                    Text(viewModel.headerRight)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(textSecondary)
                }

                if let emptyTitle = viewModel.emptyTitle {
                    Spacer()
                    Text(emptyTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(textPrimary)
                    if let sub = viewModel.emptySubtitle, !sub.isEmpty {
                        Text(sub)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundColor(textSecondary)
                            .lineLimit(2)
                    }
                    Spacer()
                } else {
                    VStack(spacing: 4) {
                        ForEach(viewModel.visibleCards) { card in
                            let cardColorIdx = min(max(card.colorIndex, 0), 7)
                            let (tokenBg, tokenText) = isDark ? darkColors[cardColorIdx] : lightColors[cardColorIdx]
                            let finalBg = card.isExam ? examBg : tokenBg
                            let finalText = card.isExam ? examColor : tokenText

                            Link(destination: URL(string: card.deepLink)!) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(card.timeRoomLine)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(finalText)
                                        .lineLimit(1)
                                    Text(card.displayTitle)
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(finalText)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(finalBg)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(card.isCurrent ? (card.isExam ? (Color(hex: "#EF4444") ?? Color.red) : accentBorder) : Color.clear, lineWidth: 1)
                                )
                            }
                        }
                    }
                    Spacer()
                    if viewModel.overflowLabel != nil || viewModel.pastCountLabel != nil {
                        VStack(alignment: .leading, spacing: 2) {
                            if let overflow = viewModel.overflowLabel {
                                Text(overflow)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(textSecondary)
                                    .lineLimit(1)
                            }
                            if let past = viewModel.pastCountLabel {
                                Text(past)
                                    .font(.system(size: 10, weight: .regular))
                                    .foregroundColor(textDimmed)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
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

// MARK: - SPEC-DYNAMIC-SQLITE-WIDGET-SYSTEM-01: Bước 4 - Three Days 4x2 View

struct ThreeDays4x2SwiftUIView: View {
    @Environment(\.colorScheme) var colorScheme
    let viewModel: ThreeDays4x2ViewModel

    var body: some View {
        let isDark = colorScheme == .dark
        let bgColor = isDark ? (Color(hex: "#262624") ?? Color.black) : Color.white
        let borderColor = isDark ? (Color(hex: "#3D3D3A") ?? Color.gray) : (Color(hex: "#E5E5E5") ?? Color.gray)
        let textPrimary = isDark ? (Color(hex: "#F1EFE8") ?? Color.white) : (Color(hex: "#1F1F1E") ?? Color.black)
        let textSecondary = isDark ? (Color(hex: "#B4B2A9") ?? Color.gray) : (Color(hex: "#5F5E5A") ?? Color.gray)
        let textDimmed = Color(hex: "#888780") ?? Color.gray
        let accentBorder = isDark ? (Color(hex: "#85B7EB") ?? Color.blue) : (Color(hex: "#378ADD") ?? Color.blue)
        let lightExamColors: [(bg: Color, text: Color)] = [
            (Color(hex: "#FEE2E2") ?? .red, Color(hex: "#DC2626") ?? .red),   // Đỏ tươi
            (Color(hex: "#FEF3C7") ?? .orange, Color(hex: "#D97706") ?? .orange), // Cam hổ phách
            (Color(hex: "#FFE4E6") ?? .pink, Color(hex: "#E11D48") ?? .pink),     // Hồng đỏ
            (Color(hex: "#FFEDD5") ?? .orange, Color(hex: "#EA580C") ?? .orange), // San hô
        ]
        let darkExamColors: [(bg: Color, text: Color)] = [
            (Color(hex: "#7F1D1D") ?? .red, Color(hex: "#FCA5A5") ?? .red),
            (Color(hex: "#78350F") ?? .orange, Color(hex: "#FCD34D") ?? .orange),
            (Color(hex: "#881337") ?? .pink, Color(hex: "#FDA4AF") ?? .pink),
            (Color(hex: "#7C2D12") ?? .orange, Color(hex: "#FDBA74") ?? .orange),
        ]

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

        Group {
            if !viewModel.hasSnapshot {
                VStack {
                    Spacer()
                    Text(viewModel.authMessage ?? "Đăng nhập để xem lịch")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(textSecondary)
                    Spacer()
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(viewModel.columns) { col in
                        VStack(alignment: .leading, spacing: 6) {
                            // Tiêu đề cột: "Hôm nay dd" / "Thứ · dd", "+N"
                            HStack {
                                Text(col.title)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                if let badge = col.badgeText {
                                    Text(badge)
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(textSecondary)
                                }
                            }

                            // Thân cột: Trống hoặc tối đa 4 thẻ môn
                            if col.isEmpty {
                                VStack {
                                    Spacer()
                                    Text(col.emptyText)
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(textDimmed)
                                        .multilineTextAlignment(.center)
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                VStack(spacing: 3) {
                                    ForEach(col.visibleCards) { card in
                                        let examPalette = isDark ? darkExamColors : lightExamColors
                                        let safeExamIdx = card.colorIndex % examPalette.count
                                        let cardBg: Color = card.isExam ? examPalette[safeExamIdx].bg : (isDark ? darkColors[card.colorIndex % 8].bg : lightColors[card.colorIndex % 8].bg)
                                        let textColor: Color = card.isExam ? examPalette[safeExamIdx].text : (isDark ? darkColors[card.colorIndex % 8].text : lightColors[card.colorIndex % 8].text)

                                        Link(destination: URL(string: card.deepLink) ?? URL(string: "tramkien://schedule")!) {
                                            VStack(alignment: .leading, spacing: 1) {
                                                // Dòng 1: "HH:mm · phòng" (vừa)
                                                Text(card.timeRoomLine)
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundColor(textColor)
                                                    .lineLimit(1)

                                                // Dòng 2: Tên môn (hỗ trợ 2 dòng khi Adaptive Card)
                                                Text(card.shortName)
                                                    .font(.system(size: 11, weight: .regular))
                                                    .foregroundColor(textColor)
                                                    .lineLimit(col.visibleCards.count > 2 ? 1 : 2)
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .background(cardBg)
                                            .cornerRadius(8)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .stroke(card.isCurrent ? (card.isExam ? (Color(hex: "#EF4444") ?? Color.red) : accentBorder) : Color.clear, lineWidth: card.isCurrent ? 1.0 : 0.0)
                                            )
                                        }
                                    }
                                    Spacer(minLength: 0)
                                    if let footer = col.footerText, col.visibleCards.count <= 2 {
                                        Text(footer)
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundColor(textDimmed)
                                            .lineLimit(2)
                                            .padding(.top, 2)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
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
                VStack(alignment: .leading, spacing: isAdaptive ? 4 : 2) {
                    ForEach(viewModel.items) { item in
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

                            HStack(alignment: .center, spacing: isAdaptive ? 8 : 6) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(barColor)
                                    .frame(width: isAdaptive ? 3.5 : 3, height: isAdaptive ? 20 : 14)

                                Text(s.timeStr)
                                    .font(.system(size: isAdaptive ? 12 : 11, weight: .medium))
                                    .foregroundColor(s.isPast ? textDimmed : textSecondary)
                                    .frame(width: isAdaptive ? 42 : 34, alignment: .leading)

                                Text(s.displayTitle)
                                    .font(.system(size: isAdaptive ? 13.5 : 11, weight: s.isExam ? .semibold : .medium))
                                    .foregroundColor(titleColor)
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                Spacer()

                                if !s.roomStr.isEmpty {
                                    Text(s.roomStr)
                                        .font(.system(size: isAdaptive ? 12 : 11, weight: .regular))
                                        .foregroundColor(s.isPast ? textDimmed : textSecondary)
                                }
                            }
                            .frame(height: isAdaptive ? 28 : 19)
                        case .emptyDays(let empty):
                            let parts = empty.displayTitle.components(separatedBy: ":")
                            let dayLabel = parts.first?.trimmingCharacters(in: .whitespaces) ?? ""
                            let statusLabel = parts.count > 1 ? parts.dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces) : "Không có lịch"
                            let dayColWidth: CGFloat = isAdaptive ? 53.5 : 43.0
                            HStack(alignment: .center, spacing: isAdaptive ? 8 : 6) {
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
        VStack(alignment: .leading, spacing: 2) {
            Text(model.line1)
                .font(.system(size: 11, weight: .bold))
                .lineLimit(1)
            if !model.line2.isEmpty {
                Text(model.line2)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            if let line3 = model.line3, !line3.isEmpty {
                Text(line3)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetAccentable()
        .widgetURL(URL(string: model.deepLinkUrl))
    }
}

struct LockScreenCircularSwiftUIView: View {
    let model: LockScreenCircularViewModel

    var body: some View {
        Gauge(value: model.progress, in: 0.0...1.0) {
            Image(systemName: "calendar")
        } currentValueLabel: {
            Text(model.centerText)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .minimumScaleFactor(0.7)
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
        .widgetURL(URL(string: model.deepLinkUrl))
    }
}

struct LockScreenInlineSwiftUIView: View {
    let model: LockScreenInlineViewModel

    var body: some View {
        Text(model.text)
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

