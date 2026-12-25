import Foundation
import UserNotifications

enum PomodoroEvent: Equatable {
    case focusCompleted(project: UUID?, isLongBreak: Bool, breakMinutes: Int)
    case breakCompleted(project: UUID?)

    var project: UUID? {
        switch self {
        case .focusCompleted(let id, _, _), .breakCompleted(let id):
            return id
        }
    }
}

struct PomodoroAlertCopy: Equatable {
    let title: String
    let body: String
    let actionTitle: String
    let secondaryActionTitle: String
    let projectToken: String
}

@MainActor
final class PomodoroNotifier: NSObject, UNUserNotificationCenterDelegate {
    nonisolated private static let focusCompletedCategoryID = "TIMEPOCKET_POMODORO_FOCUS"
    nonisolated private static let breakCompletedCategoryID = "TIMEPOCKET_POMODORO_BREAK"
    nonisolated private static let startFocusActionID = "START_FOCUS"
    nonisolated private static let absorbBreakActionID = "ABSORB_BREAK"
    nonisolated private static let unassignedToken = "__unassigned__"

    var onStartFocus: (UUID?) -> Void = { _ in }
    var onAbsorbBreak: (UUID?) -> Void = { _ in }
    private var configured = false

    private var canUseSystemNotifications: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    nonisolated static func alertCopy(
        for event: PomodoroEvent,
        projectName: String,
        language: AppLanguage
    ) -> PomodoroAlertCopy {
        let token = event.project?.uuidString ?? unassignedToken
        switch event {
        case .focusCompleted(_, let isLongBreak, let minutes):
            let title = language.choose("Focus round complete · \(projectName)", "몰입 완료 · \(projectName)")
            let restKind = isLongBreak
                ? language.choose("Long break", "긴 휴식")
                : language.choose("Short break", "짧은 휴식")
            let body = language.choose(
                "\(restKind) (\(minutes) min) started.",
                "\(minutes)분 \(restKind)이 시작됐어요."
            )
            let action = language.choose("Skip & Focus", "바로 몰입 시작")
            let secondary = language.choose("+5 min", "5분 연장")
            return PomodoroAlertCopy(
                title: title,
                body: body,
                actionTitle: action,
                secondaryActionTitle: secondary,
                projectToken: token
            )

        case .breakCompleted:
            let title = language.choose("Break complete · \(projectName)", "휴식 끝 · \(projectName)")
            let body = language.choose(
                "Ready to start your next focus round whenever you are.",
                "준비되면 다음 몰입 라운드를 시작하세요."
            )
            let action = language.choose("Start Next Focus", "다음 몰입 시작")
            let secondary = language.choose("Count Break as Focus & Continue", "휴식 시간도 몰입에 합산")
            return PomodoroAlertCopy(
                title: title,
                body: body,
                actionTitle: action,
                secondaryActionTitle: secondary,
                projectToken: token
            )
        }
    }

    nonisolated static func decodeProjectToken(_ token: String) -> UUID? {
        token == unassignedToken ? nil : UUID(uuidString: token)
    }

    func prepareAndRequestAuthorization(language: AppLanguage = .current) {
        guard canUseSystemNotifications else { return }
        let center = UNUserNotificationCenter.current()
        installCategories(on: center, language: language)
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func deliver(_ events: [PomodoroEvent], ledger: Ledger, language: AppLanguage) {
        guard canUseSystemNotifications, !events.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        installCategories(on: center, language: language)
        for event in events {
            let copy = Self.alertCopy(for: event, projectName: ledger.name(event.project), language: language)
            let content = UNMutableNotificationContent()
            content.title = copy.title
            content.body = copy.body
            switch event {
            case .focusCompleted:
                content.categoryIdentifier = Self.focusCompletedCategoryID
            case .breakCompleted:
                content.categoryIdentifier = Self.breakCompletedCategoryID
            }
            content.userInfo = ["project": copy.projectToken]
            let request = UNNotificationRequest(
                identifier: "timepocket.pomodoro.\(copy.projectToken)",
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    private func installCategories(on center: UNUserNotificationCenter, language: AppLanguage) {
        center.delegate = self
        let skipFocus = UNNotificationAction(
            identifier: Self.startFocusActionID,
            title: language.choose("Skip & Focus", "바로 몰입 시작"),
            options: []
        )
        let extendFive = UNNotificationAction(
            identifier: Self.absorbBreakActionID,
            title: language.choose("+5 min", "5분 연장"),
            options: []
        )
        let focusCategory = UNNotificationCategory(
            identifier: Self.focusCompletedCategoryID,
            actions: [extendFive, skipFocus],
            intentIdentifiers: [],
            options: []
        )

        let nextFocus = UNNotificationAction(
            identifier: Self.startFocusActionID,
            title: language.choose("Start Next Focus", "다음 몰입 시작"),
            options: []
        )
        let countBreak = UNNotificationAction(
            identifier: Self.absorbBreakActionID,
            title: language.choose("Count Break as Focus & Continue", "휴식 시간도 몰입에 합산"),
            options: []
        )
        let breakCategory = UNNotificationCategory(
            identifier: Self.breakCompletedCategoryID,
            actions: [nextFocus, countBreak],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([focusCategory, breakCategory])
        configured = true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let token = response.notification.request.content.userInfo["project"] as? String
        let actionID = response.actionIdentifier
        Task { @MainActor [weak self] in
            guard let self else { return }
            if actionID == Self.startFocusActionID, let token {
                self.onStartFocus(Self.decodeProjectToken(token))
            } else if actionID == Self.absorbBreakActionID, let token {
                self.onAbsorbBreak(Self.decodeProjectToken(token))
            }
        }
        completionHandler()
    }
}
