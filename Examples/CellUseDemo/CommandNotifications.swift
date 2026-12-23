import Foundation
import UserNotifications

@MainActor final class CommandNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = CommandNotifications()

    static let categoryID = "SKYDIVE_COMMAND_CATEGORY"
    static let sendCommandActionID = "SKYDIVE_SEND_COMMAND"
    static let stopActionID = "SKYDIVE_STOP_SESSION"
    static let promptNotificationID = "skydive-command-prompt"

    var onCommandSubmitted: ((String) -> Void)?
    var onStopRequested: (() -> Void)?

    private var installed = false

    func install() {
        guard !installed else { return }
        installed = true
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        registerCategories(on: center)
    }

    func prepare() async {
        install()
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        registerCategories(on: center)
    }

    private func registerCategories(on center: UNUserNotificationCenter) {
        let replyAction = UNTextInputNotificationAction(
            identifier: Self.sendCommandActionID,
            title: "พิมพ์คำสั่ง",
            options: [],
            textInputButtonTitle: "ส่งให้ AI",
            textInputPlaceholder: "เช่น เปิดตั้งค่าแล้วปิด Wi-Fi…"
        )
        let stopAction = UNNotificationAction(
            identifier: Self.stopActionID,
            title: "หยุด",
            options: [.destructive]
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [replyAction, stopAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func sendCommandPrompt(status: String) {
        Task {
            await prepare()
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "สั่งงาน Skydive"
            content.body = status.isEmpty
                ? "ดึงลงหรือกดค้างที่แบนเนอร์นี้เพื่อพิมพ์คำสั่งส่งให้ AI"
                : status
            content.sound = .default
            content.categoryIdentifier = Self.categoryID
            content.interruptionLevel = .timeSensitive
            let request = UNNotificationRequest(
                identifier: Self.promptNotificationID,
                content: content,
                trigger: nil
            )
            try? await center.add(request)
        }
    }

    func sendReplyFallback(_ preview: SessionNote, hidden: Bool) {
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                return
            }
            let content = UNMutableNotificationContent()
            content.title = SessionActivity.alertTitle(for: preview.kind, hidden: hidden)
            content.body = hidden ? "เปิด Skydive เพื่ออ่านข้อความ" : preview.text
            content.sound = .default
            content.categoryIdentifier = Self.categoryID
            content.interruptionLevel = .active
            let request = UNNotificationRequest(
                identifier: "skydive-reply-\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            try? await center.add(request)
        }
    }

    func clearCommandPrompt() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.promptNotificationID])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.promptNotificationID])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let actionID = response.actionIdentifier
        let replyText = (response as? UNTextInputNotificationResponse)?.userText
        await MainActor.run {
            switch actionID {
            case Self.sendCommandActionID:
                if let text = replyText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                    CommandNotifications.shared.onCommandSubmitted?(text)
                }
            case Self.stopActionID:
                CommandNotifications.shared.onStopRequested?()
            case UNNotificationDefaultActionIdentifier:
                // Tapping the banner without expanding re-opens the app cleanly.
                break
            default:
                break
            }
        }
    }
}
