import ActivityKit

struct SkydiveAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: Phase = .ready
        var levels = [Int](repeating:0,count:5)
        var turns = 0
        var issue: ControlIssue?
        var isVisionAgent = false
        var title: String {
            if let issue { return issue.title }
            if phase == .sharing && isVisionAgent { return "พร้อมรับคำสั่ง" }
            return phase.title
        }
        var sharingActive: Bool { phase.sharingActive }
        var feedbackNote: SessionNote? {
            if case .feedback(let note) = phase { return note }
            return nil
        }
    }

    enum Phase: Codable, Hashable {
        case ready, sharing, paused, feedback(SessionNote)

        var title: String {
            switch self {
            case .ready: "กำลังเชื่อมต่อ"
            case .sharing: "กำลังฟัง"
            case .paused: "หยุดชั่วคราว"
            case .feedback(let note):
                switch note.kind {
                case .reply: "คำตอบ"
                case .done: "เสร็จแล้ว"
                case .progress: "กำลังทำงาน"
                case .help: "ต้องการความช่วยเหลือ"
                }
            }
        }

        var sharingActive: Bool {
            switch self {
            case .sharing, .feedback: true
            default: false
            }
        }
    }
}
