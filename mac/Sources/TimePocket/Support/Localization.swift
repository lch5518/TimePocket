import Foundation

/// A device preference, deliberately independent of project data and backups.
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en", korean = "ko"

    private static let preference = "TimePocket.interfaceLanguage"
    var id: String { rawValue }
    var displayName: String { self == .english ? "English" : "한국어" }
    var locale: Locale { Locale(identifier: self == .english ? "en_US" : "ko_KR") }

    static func systemDefault(preferredLanguages: [String] = Locale.preferredLanguages) -> Self {
        guard let first = preferredLanguages.first?.lowercased() else { return .english }
        return first.hasPrefix("ko") ? .korean : .english
    }

    static func read(from defaults: UserDefaults, preferredLanguages: [String] = Locale.preferredLanguages) -> Self {
        if let raw = defaults.string(forKey: preference) {
            return Self(rawValue: raw) ?? .english
        }
        return systemDefault(preferredLanguages: preferredLanguages)
    }
    func save(to defaults: UserDefaults) { defaults.set(rawValue, forKey: Self.preference) }
    static var current: Self { read(from: .standard) }

    func choose(_ english: String, _ korean: String) -> String {
        self == .korean ? korean : english
    }

    func sessions(_ count: Int) -> String {
        choose(count == 1 ? "1 session" : "\(count) sessions", "\(count)건")
    }

    func duration(_ seconds: Int) -> String {
        let n = max(0, seconds)
        if n == 0 { return choose("0m","0분") }
        if n < 60 { return choose("\(n)s", "\(n)초") }
        let hours = n / 3600, minutes = n / 60 % 60
        let h = choose("\(hours)h", "\(hours)시간")
        let m = choose("\(minutes)m", "\(minutes)분")
        return hours == 0 ? m : (minutes == 0 ? h : h + " " + m)
    }

    func backupSummary(old: Ledger, new: Ledger) -> String {
        let before = old.projects.count
        let after = new.projects.count
        let oldAdj = old.adjustments.count
        let newAdj = new.adjustments.count
        if oldAdj > 0 || newAdj > 0 {
            return choose(
                "Replace all local data? Projects \(before) → \(after), sessions \(old.history.count) → \(new.history.count), adjustments \(oldAdj) → \(newAdj). Shortcuts and menu bar settings will also be replaced. This can’t be undone.",
                "프로젝트 \(before)개, 기록 \(old.history.count)건, 시간 조정 \(oldAdj)건을 백업의 프로젝트 \(after)개, 기록 \(new.history.count)건, 시간 조정 \(newAdj)건으로 교체합니다. 단축키와 메뉴바 설정도 바뀝니다. 이 작업은 되돌릴 수 없어요."
            )
        }
        return choose(
            "Replace all local data? Projects \(before) → \(after), sessions \(old.history.count) → \(new.history.count). Shortcuts and menu bar settings will also be replaced. This can’t be undone.",
            "프로젝트 \(before)개와 기록 \(old.history.count)건을 백업의 프로젝트 \(after)개와 기록 \(new.history.count)건으로 교체합니다. 단축키와 메뉴바 설정도 바뀝니다. 이 작업은 되돌릴 수 없어요."
        )
    }
}

/// Typed strings for both AppKit and SwiftUI. Project names and notes are never translated.
enum L10n {
    static func undo(_ seconds: Int) -> String {
        AppLanguage.current.choose("Undo · \(seconds)s", "전환 취소 \(seconds)초")
    }
    static func totalFocus(_ count: Int) -> String {
        let lang = AppLanguage.current
        return lang.choose("Total focus", "총 몰입 시간") + " · " + lang.sessions(count)
    }
    static func overlap(_ a: String, _ b: String, _ date: Date) -> String {
        let lang = AppLanguage.current
        let stamp = date.formatted(.dateTime.month().day().hour().minute().second().locale(lang.locale))
        return lang.choose("“\(a)” and “\(b)” overlap at \(stamp).", "‘\(a)’와 ‘\(b)’의 시간이 \(stamp)에 겹쳐요.")
    }
    static func conflict(_ keys: String) -> String {
        AppLanguage.current.choose("“\(keys)” is unavailable. Choose a different shortcut.",
                                   "‘\(keys)’ 단축키를 사용할 수 없어요. 다른 키를 선택해 주세요.")
    }

    // General
    static var language: String { AppLanguage.current.choose("Language", "언어") }
    static var general: String { AppLanguage.current.choose("General", "일반") }
    static var projects: String { AppLanguage.current.choose("Projects", "프로젝트") }
    static var shortcuts: String { AppLanguage.current.choose("Shortcuts", "단축키") }
    static var data: String { AppLanguage.current.choose("Data", "데이터") }
    static var settings: String { AppLanguage.current.choose("Settings", "설정") }
    static var openSettings: String { AppLanguage.current.choose("Settings…", "설정…") }
    static var history: String { AppLanguage.current.choose("History", "기록") }
    static var historyWindow: String { AppLanguage.current.choose("Focus History", "몰입 기록") }
    static var quit: String { AppLanguage.current.choose("Quit Time Pocket", "Time Pocket 종료") }
    static var file: String { AppLanguage.current.choose("File", "파일") }
    static var close: String { AppLanguage.current.choose("Close", "닫기") }
    static var edit: String { AppLanguage.current.choose("Edit", "편집") }
    static var editRecord: String { AppLanguage.current.choose("Edit", "수정") }
    static var undo: String { AppLanguage.current.choose("Undo", "실행 취소") }
    static var redo: String { AppLanguage.current.choose("Redo", "다시 실행") }
    static var cut: String { AppLanguage.current.choose("Cut", "오려두기") }
    static var copy: String { AppLanguage.current.choose("Copy", "복사") }
    static var paste: String { AppLanguage.current.choose("Paste", "붙여넣기") }
    static var selectAll: String { AppLanguage.current.choose("Select All", "모두 선택") }
    static var ok: String { AppLanguage.current.choose("OK", "확인") }
    static var save: String { AppLanguage.current.choose("Save", "저장") }
    static var cancel: String { AppLanguage.current.choose("Cancel", "취소") }
    static var delete: String { AppLanguage.current.choose("Delete", "삭제") }
    static var restore: String { AppLanguage.current.choose("Restore", "복원") }
    static var replace: String { AppLanguage.current.choose("Replace", "교체") }
    static var add: String { AppLanguage.current.choose("Add", "추가") }

    static var parallelTimers: String { AppLanguage.current.choose("Run projects in parallel", "여러 프로젝트 동시 실행") }
    static var parallelHint: String { AppLanguage.current.choose("Start another project without stopping the first. Overlapping time counts once in the daily total.", "다른 프로젝트를 눌러도 기존 타이머는 계속돼요. 오늘 누적에는 겹치는 시간을 한 번만 계산해요.") }
    static var exclusiveHint: String { AppLanguage.current.choose("Selecting another project saves the current session and starts the next.", "다른 프로젝트를 누르면 지금 몰입을 저장하고 새 프로젝트를 시작해요.") }
    static var parallelBusy: String { AppLanguage.current.choose("Finish the other timers before turning this off.", "타이머가 하나만 남아야 동시 실행을 끌 수 있어요.") }
    static func runningCount(_ n: Int) -> String { AppLanguage.current.choose("\(n) running", "\(n)개 진행 중") }
    static func timerCount(_ n: Int) -> String { AppLanguage.current.choose(n == 1 ? "1 timer" : "\(n) timers", "\(n)개 타이머") }
    static var projectHours: String { AppLanguage.current.choose("Project hours", "프로젝트 합계") }
    static var overlapHint: String { AppLanguage.current.choose("Overlapping time is counted once. Project shares use the sum of all project timers.", "몰입 시간에서 겹친 구간은 한 번만 세고, 프로젝트 비중은 각 프로젝트 시간의 합으로 계산해요.") }
    static var timers: String { AppLanguage.current.choose("Timers", "타이머") }

    // Timer and projects
    static var idle: String { AppLanguage.current.choose("Idle", "대기") }
    static var running: String { AppLanguage.current.choose("Focusing", "몰입 중") }
    static var paused: String { AppLanguage.current.choose("Paused", "잠시 멈춤") }
    static var sleepPause: String { AppLanguage.current.choose("Paused during sleep", "잠자기로 멈췄어요") }
    static var quitPause: String { AppLanguage.current.choose("Paused on quit", "앱을 종료할 때 멈췄어요") }
    static var saved: String { AppLanguage.current.choose("Saved", "저장됨") }
    static var unassigned: String { AppLanguage.current.choose("Unassigned", "미분류") }
    static var focusSession: String { AppLanguage.current.choose("Current session ", "이번 몰입 ") }
    static var todayTotal: String { AppLanguage.current.choose("Today’s total", "오늘 누적") }
    static var pause: String { AppLanguage.current.choose("Pause", "잠시 멈추기") }
    static var resume: String { AppLanguage.current.choose("Resume", "계속하기") }
    static var finish: String { AppLanguage.current.choose("Finish", "마치기") }
    static var withoutProject: String { AppLanguage.current.choose("Start without a project", "프로젝트 없이 시작") }
    static var projectName: String { AppLanguage.current.choose("Project name", "프로젝트 이름") }
    static var newProject: String { AppLanguage.current.choose("New Project", "새 프로젝트") }
    static var addProject: String { AppLanguage.current.choose("Add a project", "프로젝트 추가") }
    static var addOnly: String { AppLanguage.current.choose("Add Only", "추가만") }
    static var addAndStart: String { AppLanguage.current.choose("Add & Start", "만들고 시작") }
    static var editProject: String { AppLanguage.current.choose("Edit Project", "프로젝트 변경") }
    static var editNameKey: String { AppLanguage.current.choose("Edit Name and Shortcut…", "이름 및 단축키 변경…") }
    static var moveUp: String { AppLanguage.current.choose("Move Up", "위로 이동") }
    static var moveDown: String { AppLanguage.current.choose("Move Down", "아래로 이동") }
    static var up: String { AppLanguage.current.choose("Move up", "위로") }
    static var down: String { AppLanguage.current.choose("Move down", "아래로") }
    static var archive: String { AppLanguage.current.choose("Archive", "보관") }
    static var archived: String { AppLanguage.current.choose("Archived", "보관함") }
    static var name: String { AppLanguage.current.choose("Name", "이름") }
    static var order: String { AppLanguage.current.choose("Project order", "목록 순서") }
    static var projectHint: String { AppLanguage.current.choose("Add your first project.", "프로젝트를 추가해 보세요.") }
    static var viewHistory: String { AppLanguage.current.choose("View history", "기록 보기") }
    static var confirmTime: String { AppLanguage.current.choose("Check the end time", "종료 시각을 확인해 주세요") }
    static var lastKnown: String { AppLanguage.current.choose("This is the last confirmed time. Time while the app was closed is excluded.", "마지막으로 확인한 시각을 표시했어요. 앱이 꺼져 있던 시간은 자동으로 더하지 않아요.") }
    static var saveThrough: String { AppLanguage.current.choose("Save to This Time", "여기까지 저장") }

    // Preferences
    static var settingsFailure: String { AppLanguage.current.choose("Couldn’t apply these settings", "설정을 적용하지 못했어요") }
    static var backupSuccess: String { AppLanguage.current.choose("Backup saved", "백업 파일을 저장했어요") }
    static var restoreConfirm: String { AppLanguage.current.choose("Replace the records on this Mac?", "이 Mac의 기록을 교체할까요?") }
    static var finishFirst: String { AppLanguage.current.choose("Finish your session first.", "몰입을 먼저 마쳐 주세요.") }
    static var menuBar: String { AppLanguage.current.choose("Menu Bar", "메뉴바") }
    static var timeDisplay: String { AppLanguage.current.choose("Time display", "시간 표시") }
    static var currentTimer: String { AppLanguage.current.choose("Current timer", "현재 타이머") }
    static var iconOnly: String { AppLanguage.current.choose("Show icon only", "아이콘만 표시") }
    static var iconOnlyHint: String {
        AppLanguage.current.choose("When space is tight, only the icon is shown. Hover to see both times.",
                                   "공간이 좁으면 아이콘만 표시해요. 마우스를 올리면 두 시간을 모두 볼 수 있어요.")
    }
    static var showName: String { AppLanguage.current.choose("Show project name", "프로젝트 이름 표시") }
    static var nameHint: String { AppLanguage.current.choose("Shows up to six characters. Others may see the name when you share your screen.", "이름을 켜면 앞 6자까지 표시됩니다. 화면 공유 중에도 보일 수 있어요.") }
    static var atLogin: String { AppLanguage.current.choose("Open at login", "로그인 시 자동 실행") }
    static var loginHelp: String { AppLanguage.current.choose("Allow login items in System Settings", "시스템 설정에서 로그인 항목 허용") }
    static var focus: String { AppLanguage.current.choose("Focus", "몰입") }
    static var sleep: String { AppLanguage.current.choose("Mac sleeps", "Mac 잠자기") }
    static var autoPause: String { AppLanguage.current.choose("Pause automatically", "자동 일시정지") }
    static var lock: String { AppLanguage.current.choose("Screen locks", "화면 잠금") }
    static var keepTiming: String { AppLanguage.current.choose("Keep timing", "계속 기록") }
    static var idleReminder: String { AppLanguage.current.choose("Away prompt", "자리 비움 확인") }
    static var idleReminderHint: String { AppLanguage.current.choose("Asks whether to keep or discard idle time when you return while a timer is running.", "타이머 실행 중 자리를 비웠다가 돌아오면 비운 시간을 유지할지 제외할지 물어봐요.") }
    static func idleDetectedTitle(_ duration: String) -> String {
        AppLanguage.current.choose("Away for \(duration)", "\(duration) 동안 자리를 비웠어요")
    }
    static var idleDetectedDetail: String { AppLanguage.current.choose("No keyboard or pointer activity was detected while focusing.", "몰입 타이머가 돌아가는 동안 입력이 없었어요.") }
    static var keepIdleTime: String { AppLanguage.current.choose("Keep Time", "시간 유지") }
    static var discardAndContinue: String { AppLanguage.current.choose("Exclude & Continue", "제외 후 계속") }
    static var discardAndPause: String { AppLanguage.current.choose("Exclude & Pause", "제외 후 멈춤") }
    static var moveIdleToProject: String { AppLanguage.current.choose("Move to Project…", "다른 프로젝트로 기록…") }
    static var sleepPausedBanner: String { AppLanguage.current.choose("Paused when your Mac slept", "Mac 잠자기로 일시정지됐어요") }
    static var startedEarlier: String { AppLanguage.current.choose("Started earlier…", "시작 시각 앞당기기") }
    static func minutesEarlier(_ minutes: Int) -> String { AppLanguage.current.choose("-\(minutes)m", "-\(minutes)분") }
    static var timerNotRunning: String { AppLanguage.current.choose("Start or resume the timer first.", "타이머가 실행 중일 때만 시작 시각을 바꿀 수 있어요.") }
    static var discard: String { AppLanguage.current.choose("Discard", "버리기") }
    static var addSession: String { AppLanguage.current.choose("Add Session", "세션 추가") }
    static var addSessionMenu: String { AppLanguage.current.choose("Add Session…", "세션 직접 추가…") }
    static var undoSwitch: String { AppLanguage.current.choose("Undo a project switch", "프로젝트 전환 취소") }
    static var withinTen: String { AppLanguage.current.choose("Within 10 seconds", "전환 후 10초 이내") }
    static var quitHint: String { AppLanguage.current.choose("Quitting pauses all running timers.", "진행 중인 몰입은 멈춘 상태로 보관합니다.") }
    static var togglePanel: String { AppLanguage.current.choose("Show or hide panel", "패널 열기 및 닫기") }
    static var toggleTimer: String { AppLanguage.current.choose("Pause or resume", "일시정지 및 재개") }
    static var globalKeys: String { AppLanguage.current.choose("Global shortcuts", "전역 단축키") }
    static var shortcutHelp: String { AppLanguage.current.choose("Click a button and press a key with ⌃, ⌥ or ⌘. Try ⌃⇧1. Press Esc to cancel.", "버튼을 누른 뒤 ⌃, ⌥, ⌘ 중 하나 이상과 다른 키를 함께 누르세요. 예를 들어 ⌃⇧1을 쓸 수 있어요. Esc로 취소합니다.") }
    static var switchKeys: String { AppLanguage.current.choose("Start or resume projects", "프로젝트 시작 및 재개") }
    static var noProjects: String { AppLanguage.current.choose("Add a project first.", "프로젝트를 먼저 추가해 주세요.") }
    static var keyInUse: String { AppLanguage.current.choose("Another action already uses that shortcut.", "이미 다른 동작에 지정한 키예요.") }
    static var clearShortcut: String { AppLanguage.current.choose("Clear shortcut", "단축키 해제") }
    static var recordShortcut: String { AppLanguage.current.choose("Set Shortcut", "단축키 지정") }
    static var pressKeys: String { AppLanguage.current.choose("Press keys…", "키를 누르세요") }
    static var localData: String { AppLanguage.current.choose("On This Mac", "이 Mac에 저장된 데이터") }
    static var completed: String { AppLanguage.current.choose("Completed sessions", "마친 몰입") }
    static var noSync: String { AppLanguage.current.choose("Data stays on this Mac. It doesn’t sync with your iPhone.", "이 Mac에만 저장하며 iPhone과 동기화하지 않아요.") }
    static var exportBackup: String { AppLanguage.current.choose("Export Backup…", "백업 내보내기…") }
    static var restoreBackup: String { AppLanguage.current.choose("Restore Backup…", "백업 복원…") }
    static var manualBackup: String { AppLanguage.current.choose("Manual backup", "수동 백업") }
    static var backupBusy: String { AppLanguage.current.choose("Finish all timers and breaks before exporting or restoring a backup.", "모든 타이머와 휴식을 마친 뒤 백업하거나 복원할 수 있어요.") }
    static var backupHint: String { AppLanguage.current.choose("The JSON file contains unencrypted projects, sessions, notes and shortcuts. Save it somewhere private.", "프로젝트, 기록, 메모와 단축키를 암호화하지 않은 JSON 파일로 저장합니다. 안전한 위치를 선택하세요.") }

    // History
    static var day: String { AppLanguage.current.choose("Day", "일") }
    static var week: String { AppLanguage.current.choose("Week", "주") }
    static var month: String { AppLanguage.current.choose("Month", "월") }
    static var all: String { AppLanguage.current.choose("All", "전체") }
    static var noRecords: String { AppLanguage.current.choose("No sessions in this period", "이 기간에는 기록이 없어요") }
    static var goToday: String { AppLanguage.current.choose("Go to Today", "오늘로") }
    static var allRecords: String { AppLanguage.current.choose("All Sessions", "전체 기록") }
    static var deleteConfirm: String { AppLanguage.current.choose("Delete this session?", "이 기록을 삭제할까요?") }
    static var deleteDetail: String { AppLanguage.current.choose("All intervals in this session will be deleted.", "이 기록의 모든 구간이 삭제됩니다.") }
    static var saveFailed: String { AppLanguage.current.choose("Couldn’t save this session", "기록을 저장할 수 없어요") }
    static var period: String { AppLanguage.current.choose("Period", "기간") }
    static var previous: String { AppLanguage.current.choose("Previous period", "이전 기간") }
    static var next: String { AppLanguage.current.choose("Next period", "다음 기간") }
    static var today: String { AppLanguage.current.choose("Today", "오늘") }
    static var byProject: String { AppLanguage.current.choose("Time by project", "프로젝트별 시간") }
    static var showAll: String { AppLanguage.current.choose("Show All", "전체 보기") }
    static var ongoing: String { AppLanguage.current.choose("In progress", "진행 중") }
    static var review: String { AppLanguage.current.choose("Review needed", "확인 필요") }
    static var editSession: String { AppLanguage.current.choose("Edit Session", "몰입 기록 수정") }
    static var start: String { AppLanguage.current.choose("Start", "시작") }
    static var end: String { AppLanguage.current.choose("End", "종료") }
    static var note: String { AppLanguage.current.choose("Note (optional)", "메모 (선택)") }
    static var activeNotePlaceholder: String { AppLanguage.current.choose("Add a focus note…", "무엇에 몰입 중인가요? (메모)") }
    static var switchToProjectMenu: String { AppLanguage.current.choose("Switch to This Project", "이 프로젝트로 전환") }
    static var exportReport: String { AppLanguage.current.choose("Share or Export", "공유 및 내보내기") }
    static var copySummary: String { AppLanguage.current.choose("Copy Summary", "요약 복사") }
    static var summaryCopied: String { AppLanguage.current.choose("Copied", "복사됨") }
    static var exportCSV: String { AppLanguage.current.choose("Export CSV…", "CSV 내보내기…") }
    static var total: String { AppLanguage.current.choose("Total time", "전체 시간") }
    static var sessionChanged: String { AppLanguage.current.choose("This session changed. Close and reopen it to edit.", "기록이 바뀌었어요. 다시 열어 주세요.") }

    // Storage and validation
    static var dbNotOpen: String { AppLanguage.current.choose("Couldn’t open the database.", "저장소를 열 수 없어요.") }
    static var dbIssue: String { AppLanguage.current.choose("Check the local database. ", "저장소를 확인해 주세요. ") }
    static var emptyRecord: String { AppLanguage.current.choose("A saved record is empty.", "저장된 기록이 비어 있어요.") }
    static var needsReview: String { AppLanguage.current.choose("Review your paused session first.", "먼저 멈춘 기록을 확인해 주세요.") }
    static var savePrevious: String { AppLanguage.current.choose("Save the previous session first.", "먼저 이전 몰입을 저장해 주세요.") }
    static var endAfterStart: String { AppLanguage.current.choose("Enter an end time after the session started.", "몰입 시작 이후의 종료 시각을 입력해 주세요.") }
    static var sessionMissing: String { AppLanguage.current.choose("Session not found.", "기록을 찾지 못했어요.") }
    static var invalidEnd: String { AppLanguage.current.choose("The end must be after the start and no later than now.", "종료는 시작보다 늦고 현재 시각 이하여야 해요.") }
    static var clockChanged: String { AppLanguage.current.choose("The clock moved back. Check the end time.", "시계가 이전 시각으로 변경됐어요. 종료 시각을 확인해 주세요.") }
    static var invalidName: String { AppLanguage.current.choose("Use 1–80 characters and avoid reserved names.", "미분류를 제외하고 1~80자로 이름을 입력해 주세요.") }
    static var alreadyArchived: String { AppLanguage.current.choose("This project is archived. Restore it in Settings.", "보관한 프로젝트예요. 설정에서 복원해 주세요.") }
    static var duplicateName: String { AppLanguage.current.choose("A project with this name already exists.", "같은 이름의 프로젝트가 있어요.") }
    static var missingProject: String { AppLanguage.current.choose("Project not found.", "프로젝트를 찾을 수 없어요.") }
    static var finishProject: String { AppLanguage.current.choose("Finish the current session before archiving this project.", "먼저 이 프로젝트의 몰입을 마쳐 주세요.") }
    static var unavailable: String { AppLanguage.current.choose("This project is unavailable.", "선택할 수 없는 프로젝트예요.") }
    static var undoExpired: String { AppLanguage.current.choose("The undo period has ended. You can still change the project in History.", "전환 취소 시간이 지났어요. 기록에서 프로젝트를 바꿀 수 있어요.") }
    static var invalidBackup: String { AppLanguage.current.choose("This backup version is unsupported or contains an active session.", "지원하지 않는 백업 버전이거나 진행 중인 기록이 있어요.") }
    static var invalidFile: String { AppLanguage.current.choose("The file contains invalid projects, shortcuts or sessions.", "파일의 프로젝트, 키 조합 또는 기록 형식이 올바르지 않아요.") }
    static var checkTimes: String { AppLanguage.current.choose("Check the start and end times.", "시작과 종료 시각을 확인해 주세요.") }
    static var hotkeyFailed: String { AppLanguage.current.choose("Couldn’t register the shortcut.", "단축키를 등록하지 못했어요.") }
    static var demoDevelopment: String { AppLanguage.current.choose("Development", "개발") }
    static var demoMeetings: String { AppLanguage.current.choose("Meetings", "회의") }
    static var demoWriting: String { AppLanguage.current.choose("Writing", "문서 작업") }
}

extension L10n {
    static var timerMode: String { AppLanguage.current.choose("Timer mode", "타이머 모드") }
    static var stopwatch: String { AppLanguage.current.choose("Stopwatch", "일반 타이머") }
    static var pomodoro: String { AppLanguage.current.choose("Pomodoro", "뽀모도르") }
    static var shortBreak: String { AppLanguage.current.choose("Short break", "짧은 휴식") }
    static var longBreak: String { AppLanguage.current.choose("Long break", "긴 휴식") }
    static var ready: String { AppLanguage.current.choose("Ready", "준비 완료") }
    static var restOver: String { AppLanguage.current.choose("Break complete", "휴식 끝") }
    static var nextFocus: String { AppLanguage.current.choose("Start next focus", "다음 몰입 시작") }
    static var skipBreak: String { AppLanguage.current.choose("Skip & focus", "바로 몰입 시작") }
    static var endCycle: String { AppLanguage.current.choose("End cycle", "사이클 종료") }
    static var extendFiveMinutes: String { AppLanguage.current.choose("+5m", "+5분") }
    static var extendFiveMinutesHelp: String { AppLanguage.current.choose("Extend this Pomodoro round by 5 minutes", "현재 뽀모도르 라운드를 5분 연장합니다") }
    static var absorbBreakContinue: String { AppLanguage.current.choose("Include Time & Continue", "지나간 시간 포함해 계속") }
    static var absorbBreakHelp: String { AppLanguage.current.choose("Count elapsed break time as focus and continue this round", "휴식으로 지나간 시간도 몰입에 합산하고 계속 진행합니다") }
    static var remaining: String { AppLanguage.current.choose("Time left ", "남은 시간 ") }
    static var elapsed: String { AppLanguage.current.choose("Elapsed", "경과") }
    static var longEvery: String { AppLanguage.current.choose("Long break after", "긴 휴식 간격") }
    static var sound: String { AppLanguage.current.choose("Play a sound when focus or rest ends", "몰입과 휴식이 끝날 때 소리 재생") }
    static var adjustLater: String { AppLanguage.current.choose("Finish the cycle to change durations.", "사이클을 마친 뒤 시간을 변경할 수 있어요.") }
    static var pomoHint: String {
        AppLanguage.current.choose("Choose Pomodoro in the menu bar panel, then click a project. Breaks start automatically. Start the next focus when you’re ready.",
                                   "메뉴바 패널에서 뽀모도르를 선택하고 프로젝트를 누르세요. 휴식은 자동으로 시작돼요. 다음 몰입은 준비되면 직접 시작하세요.")
    }
    static func length(_ n: Int) -> String { AppLanguage.current.choose("\(n) min", "\(n)분") }
    static var minuteUnit: String { AppLanguage.current.choose("min", "분") }
    static var roundUnit: String { AppLanguage.current.choose("rounds", "회") }

    // Project colors
    static var projectColor: String { AppLanguage.current.choose("Color", "색상") }
    static var editNameColorKey: String { AppLanguage.current.choose("Edit Name, Color and Shortcut…", "이름, 색상 및 단축키 변경…") }
}

// Time adjustments
extension L10n {
    static var adjustTime: String { AppLanguage.current.choose("Adjust Time", "시간 조정") }
    static var adjustTimeMenu: String { AppLanguage.current.choose("Adjust Time…", "시간 조정…") }
    static var adjustmentMode: String { AppLanguage.current.choose("Action", "방식") }
    static var addTime: String { AppLanguage.current.choose("Add (+)", "추가 (+)") }
    static var subtractTime: String { AppLanguage.current.choose("Subtract (−)", "차감 (−)") }
    static var project: String { AppLanguage.current.choose("Project", "프로젝트") }
    static var date: String { AppLanguage.current.choose("Date", "날짜") }
    static var duration: String { AppLanguage.current.choose("Duration", "시간") }
    static var hours: String { AppLanguage.current.choose("Hours", "시간") }
    static var minutes: String { AppLanguage.current.choose("Minutes", "분") }
    static var dayTotalPreview: String { AppLanguage.current.choose("Day total", "해당 날짜 합계") }
    static var apply: String { AppLanguage.current.choose("Apply", "적용") }
    static var manualAdjustments: String { AppLanguage.current.choose("Manual adjustments", "수동 시간 조정") }
    static var deleteAdjustmentConfirm: String { AppLanguage.current.choose("Delete this adjustment?", "이 시간 조정을 삭제할까요?") }
    static var deleteAdjustmentDetail: String { AppLanguage.current.choose("The project total for that day will be updated.", "해당 날짜의 프로젝트 합계가 다시 계산됩니다.") }
    static var invalidAdjustmentDuration: String { AppLanguage.current.choose("Enter a non-zero duration up to 24 hours.", "0보다 크고 24시간 이하인 시간을 입력해 주세요.") }
    static var invalidAdjustmentDate: String { AppLanguage.current.choose("Choose today or an earlier date.", "오늘 또는 이전 날짜를 선택해 주세요.") }
    static var subtractExceedsTotal: String { AppLanguage.current.choose("Can’t subtract more than the time recorded on that day.", "해당 날짜에 기록된 시간보다 더 많이 차감할 수 없어요.") }
    static var addExceedsDayLength: String { AppLanguage.current.choose("A project’s daily total can’t exceed the length of that day.", "한 프로젝트의 하루 합계는 그날의 전체 시간을 넘을 수 없어요.") }
    static var invalidAdjustmentInput: String { AppLanguage.current.choose("Enter whole numbers for hours and minutes.", "시간과 분에는 0 이상의 정수만 입력해 주세요.") }
    static var trimOrphanNotice: String { AppLanguage.current.choose("Manual subtractions that exceed the remaining time on that day will be trimmed automatically.", "해당 날짜의 남은 시간을 초과하는 수동 차감 기록은 자동으로 조정됩니다.") }
    static var adjustmentZeroDuration: String { AppLanguage.current.choose("Enter a duration greater than zero.", "0보다 큰 시간을 입력해 주세요.") }
    static func adjustmentCount(_ count: Int) -> String {
        AppLanguage.current.choose(count == 1 ? "1 adjustment" : "\(count) adjustments", "\(count)건")
    }
    static func signedDuration(_ seconds: TimeInterval, language: AppLanguage = .current) -> String {
        let sign = seconds < 0 ? "−" : "+"
        return sign + Clock.brief(abs(seconds), language: language)
    }
}

// Software updates
extension L10n {
    static var softwareUpdate: String { AppLanguage.current.choose("Software Update", "소프트웨어 업데이트") }
    static var autoCheckUpdates: String { AppLanguage.current.choose("Automatically check for updates", "업데이트 자동 확인") }
    static var checkForUpdates: String { AppLanguage.current.choose("Check for Updates", "업데이트 확인") }
    static var checkForUpdatesMenu: String { AppLanguage.current.choose("Check for Updates…", "업데이트 확인…") }
    static var checkingUpdates: String { AppLanguage.current.choose("Checking for updates…", "업데이트 확인 중…") }
    static var upToDate: String { AppLanguage.current.choose("You’re up to date.", "최신 버전입니다.") }
    static func updateAvailable(_ version: String) -> String {
        AppLanguage.current.choose("Update available · \(version)", "새 버전 \(version) 사용 가능")
    }
    static func updateAvailableDetail(_ version: String) -> String {
        AppLanguage.current.choose("Time Pocket \(version) is ready to install.", "Time Pocket \(version) 버전을 설치할 수 있어요.")
    }
    static var updateNow: String { AppLanguage.current.choose("Update", "업데이트") }
    static var installAndRestart: String { AppLanguage.current.choose("Install & Restart", "설치 및 재시작") }
    static var releaseNotes: String { AppLanguage.current.choose("Release Notes", "릴리스 노트") }
    static func downloadingUpdate(_ percent: Int) -> String {
        AppLanguage.current.choose("Downloading update… \(percent)%", "업데이트 다운로드 중… \(percent)%")
    }
    static var verifyingUpdate: String { AppLanguage.current.choose("Verifying signature & notarization…", "서명 및 Apple 공증 확인 중…") }
    static var installingUpdate: String { AppLanguage.current.choose("Installing and restarting…", "설치 후 재시작하는 중…") }
    static var openVerifiedDMG: String { AppLanguage.current.choose("Open Installer DMG", "설치 DMG 열기") }
    static var manualInstallHint: String {
        AppLanguage.current.choose("This copy isn’t in a writable Applications folder. The verified DMG was saved to Downloads — drag Time Pocket into Applications to finish updating.",
                                   "현재 위치에서는 앱을 자동 교체할 수 없어요. 검증된 DMG를 다운로드 폴더에 저장했으니 Applications로 드래그해 업데이트를 마쳐 주세요.")
    }
    static var updateHint: String {
        AppLanguage.current.choose("Downloads are verified with SHA-256, Developer ID and Apple notarization. Running timers pause safely before restarting.",
                                   "다운로드한 파일은 SHA-256, Developer ID 서명 및 Apple 공증을 모두 검증합니다. 진행 중인 타이머는 재시작 전에 안전하게 일시정지돼요.")
    }
    static var updateCheckFailed: String { UpdateError.checkFailed.message(in: .current) }
    static var updateDownloadFailed: String { UpdateError.downloadFailed.message(in: .current) }
    static var updateChecksumMismatch: String { UpdateError.checksumMismatch.message(in: .current) }
    static var updateVerifyFailed: String { UpdateError.verifyFailed.message(in: .current) }
    static var updateSignatureFailed: String { UpdateError.signatureFailed.message(in: .current) }
    static var updateInstallFailed: String { UpdateError.installFailed.message(in: .current) }
    static var updateCloseDialogsFirst: String { UpdateError.closeDialogsFirst.message(in: .current) }
    static var updateRestartBlocked: String { UpdateError.restartBlocked.message(in: .current) }
    static var tryAgain: String { AppLanguage.current.choose("Try Again", "다시 시도") }
}

// Weekly targets & automatic local backups
extension L10n {
    static var weeklyTarget: String { AppLanguage.current.choose("Weekly target", "주간 목표") }
    static var clearWeeklyTarget: String { AppLanguage.current.choose("Clear weekly target", "주간 목표 지우기") }
    static var invalidWeeklyGoal: String {
        AppLanguage.current.choose("Enter a weekly target up to 168 hours.", "주간 목표는 최대 168시간까지 입력할 수 있어요.")
    }
    static var invalidWeeklyGoalInput: String {
        AppLanguage.current.choose("Enter whole numbers for hours and minutes.", "시간과 분에는 0 이상의 정수만 입력해 주세요.")
    }
    static func weeklyTargetBadge(_ minutes: Int, language: AppLanguage = .current) -> String {
        let duration = Clock.brief(TimeInterval(minutes * 60), language: language)
        return language.choose("\(duration)/wk", "주 \(duration)")
    }
    static func weeklyTargetProgress(_ progress: WeeklyTargetProgress, language: AppLanguage = .current) -> String {
        let tracked = Clock.brief(progress.trackedSeconds, language: language)
        let target = Clock.brief(progress.goalSeconds, language: language)
        return language.choose(
            "\(tracked) of \(target) (\(progress.percent)%)",
            "주간 목표 \(target) 중 \(tracked) (\(progress.percent)%)"
        )
    }

    static var autoBackups: String { AppLanguage.current.choose("Automatic backups", "자동 로컬 백업") }
    static var autoBackupSaved: String { AppLanguage.current.choose("Saved snapshots", "저장된 백업") }
    static var showInFinder: String { AppLanguage.current.choose("Show in Finder", "폴더 열기") }
    static var autoBackupHint: String {
        AppLanguage.current.choose(
            "Saves one daily snapshot locally and keeps the 7 most recent days.",
            "하루에 한 번 로컬 백업을 자동 저장하며 최근 7일치를 보관해요."
        )
    }
    static var backupRunningHint: String {
        AppLanguage.current.choose(
            "Export includes all completed records now; active timers will be included once finished. Finish all timers and breaks before restoring a backup.",
            "지금까지 마친 기록을 바로 백업할 수 있어요. 진행 중인 타이머는 마친 뒤에 포함됩니다. 백업을 복원하려면 먼저 모든 타이머와 휴식을 마쳐 주세요."
        )
    }
    static func autoBackupStatusText(_ status: AutoBackupStatus, language: AppLanguage = .current) -> String {
        guard status.count > 0, let latest = status.latestDate else {
            return language.choose("None yet", "아직 없음")
        }
        let stamp = latest.formatted(.dateTime.year().month().day().locale(language.locale))
        return language.choose(
            status.count == 1 ? "1 snapshot · \(stamp)" : "\(status.count) snapshots · \(stamp)",
            "\(status.count)개 · 최근 \(stamp)"
        )
    }
}

// First-session onboarding
extension L10n {
    static var firstSessionTipTitle: String {
        AppLanguage.current.choose("Keep Time Pocket within reach", "다음에도 바로 시작해 보세요")
    }
    static var firstSessionTipBody: String {
        AppLanguage.current.choose(
            "Stay ready after restarting your Mac or open the panel from any app.",
            "Mac을 재시동해도 바로 실행되고, 어느 앱에서나 단축키로 열 수 있어요."
        )
    }
    static var enableOpenAtLogin: String {
        AppLanguage.current.choose("Enable Open at Login", "로그인 시 자동 실행 켜기")
    }
    static var setPanelShortcut: String {
        AppLanguage.current.choose("Set Panel Shortcut…", "패널 단축키 지정…")
    }
}
