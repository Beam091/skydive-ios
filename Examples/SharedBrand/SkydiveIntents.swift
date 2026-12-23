import AppIntents
import Foundation

/// Bridge invoked by `LiveActivityIntent` inside the main app process so the
/// shared target compiles cleanly for both `CellUseDemo` and `SkydiveActivity`
/// without requiring an App Group entitlement or app-only APIs in the extension.
@MainActor enum SkydiveIntentBridge {
    static var onCommand: (() async -> Void)?
    static var onStop: (() async -> Void)?

    static func triggerCommand() async {
        await onCommand?()
    }

    static func triggerStop() async {
        await onStop?()
    }
}

struct CommandSkydiveIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "สั่งงาน Skydive"
    static let description = IntentDescription("ส่งการแจ้งเตือนที่มีช่องพิมพ์คำสั่ง เพื่อสั่งงาน Skydive โดยไม่ต้องสลับออกจากแอปปัจจุบัน")
    static var supportedModes: IntentModes { .background }

    @MainActor func perform() async throws -> some IntentResult {
        await SkydiveIntentBridge.triggerCommand()
        return .result()
    }
}

struct StopSkydiveIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "หยุด Skydive"
    static let description = IntentDescription("หยุดการทำงานของ Skydive ทันที")
    static var supportedModes: IntentModes { .background }

    @MainActor func perform() async throws -> some IntentResult {
        await SkydiveIntentBridge.triggerStop()
        return .result()
    }
}
