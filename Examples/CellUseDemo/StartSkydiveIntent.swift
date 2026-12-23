import AppIntents
import Foundation
import Observation

// Handoff survives a cold launch in memory only. Never start sharing later
// from an old shortcut request or resume an explicitly paused session.
@MainActor @Observable final class SkydiveLaunch {
    static let shared = SkydiveLaunch()
    private(set) var pending: Date?
    private(set) var pendingCommand: String?

    func request(command: String? = nil) {
        pending = Date()
        pendingCommand = command
    }

    func consume() -> Bool {
        guard let pending else { return false }
        self.pending = nil
        return (0...10).contains(-pending.timeIntervalSinceNow)
    }

    func consumeCommand() -> String? {
        guard let command = pendingCommand else { return nil }
        pendingCommand = nil
        return command
    }
}

struct StartSkydiveIntent: AppIntent {
    static let title: LocalizedStringResource = "เริ่ม Skydive"
    static let description = IntentDescription("เปิด Skydive และเริ่มเซสชันควบคุม iPhone ตามโหมดที่ตั้งค่าไว้")
    static var supportedModes: IntentModes { .foreground(.immediate) }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @MainActor func perform() async throws -> some IntentResult {
        SkydiveLaunch.shared.request()
        return .result()
    }
}

struct AskSkydiveIntent: AppIntent {
    static let title: LocalizedStringResource = "สั่งงาน Skydive"
    static let description = IntentDescription("แสดงกล่องพิมพ์ข้อความให้ AI Agent ทำงานทันทีโดยไม่ต้องสลับออกจากแอป")
    static var supportedModes: IntentModes { .background }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @Parameter(
        title: "คำสั่ง",
        description: "งานที่ต้องการให้ Skydive ทำบนหน้าจอ",
        requestValueDialog: "ต้องการให้ Skydive ทำอะไร?"
    )
    var command: String

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply = SkydiveCommandCenter.shared.submitCommandFromShortcut(command)
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct SkydiveShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskSkydiveIntent(),
            phrases: [
                "สั่งงาน \(.applicationName)",
                "ให้ \(.applicationName) ช่วยทำ"
            ],
            shortTitle: "สั่งงาน Skydive",
            systemImageName: "text.bubble.fill"
        )
        AppShortcut(
            intent: StartSkydiveIntent(),
            phrases: [
                "Start \(.applicationName)",
                "Start a session in \(.applicationName)",
                "เริ่ม \(.applicationName)"
            ],
            shortTitle: "เริ่ม Skydive",
            systemImageName: "waveform"
        )
    }
}
