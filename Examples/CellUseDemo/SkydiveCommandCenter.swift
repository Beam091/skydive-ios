import Foundation

/// Central owner of the active phone control session, Vision Agent loop,
/// Voice session stop hook, Dynamic Island intent bridge, and inline reply notifications.
@MainActor final class SkydiveCommandCenter {
    static let shared = SkydiveCommandCenter()

    let model = ProbeModel()
    let settings = ProviderSettings()
    let agentRunner = OpenAIAgentRunner()

    /// Registered by `GlideHome` so Dynamic Island Stop can also stop a Voice (WebRTC) session.
    var onStopVoiceSession: (() -> Void)?

    private var installed = false

    func install() {
        guard !installed else { return }
        installed = true

        CommandNotifications.shared.onCommandSubmitted = { [weak self] text in
            self?.submitCommand(text)
        }
        CommandNotifications.shared.onStopRequested = { [weak self] in
            self?.stopAll()
        }
        CommandNotifications.shared.install()

        SkydiveIntentBridge.onCommand = { [weak self] in
            guard let self else { return }
            if self.settings.mode == .visionAgent {
                let status = self.agentRunner.runningTask
                    ? "กำลังทำ: \(self.agentRunner.currentGoal) (พิมพ์ใหม่เพื่อเปลี่ยนคำสั่ง)"
                    : "ดึงลงหรือกดค้างที่แบนเนอร์นี้เพื่อพิมพ์คำสั่งให้ Skydive"
                CommandNotifications.shared.sendCommandPrompt(status: status)
            } else {
                CommandNotifications.shared.sendCommandPrompt(
                    status: "ตอนนี้ใช้โหมดเสียงอยู่ สลับเป็น Vision Agent ในหน้าตั้งค่าเพื่อพิมพ์สั่งงาน"
                )
            }
        }
        SkydiveIntentBridge.onStop = { [weak self] in
            self?.stopAll()
        }
    }

    func submitCommand(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        settings.mode = .visionAgent
        agentRunner.runCommand(trimmed, model: model, settings: settings)
    }

    func submitCommandFromShortcut(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "ไม่ได้รับคำสั่ง กรุณาลองใหม่อีกครั้ง"
        }
        guard settings.isConfigured else {
            return "กรุณาเปิด Skydive แล้วตั้งค่า Base URL, API Key และ Model ก่อนใช้งาน"
        }
        settings.mode = .visionAgent
        if agentRunner.sessionActive {
            agentRunner.runCommand(trimmed, model: model, settings: settings)
            return "ส่งคำสั่งให้ Skydive เริ่มทำงานแล้ว"
        } else {
            SkydiveLaunch.shared.request(command: trimmed)
            return "กำลังเตรียมเชื่อมต่อ Skydive เพื่อทำคำสั่ง: \(trimmed)"
        }
    }

    func stopAll() {
        agentRunner.stopSession()
        onStopVoiceSession?()
    }
}
