import Foundation

// Plain text only. Only the bounded preview goes into a Live Activity.
// Never pass these strings to input delivery or the diagnostic recorder.
struct SessionNote: Codable, Hashable, Sendable {
    enum Kind: String, Codable { case progress, reply, help, done }
    let kind: Kind
    let text: String

    init?(_ kind: Kind, _ raw: String?) {
        guard let raw else { return nil }
        let clean = String(raw.unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) || CharacterSet.whitespacesAndNewlines.contains($0)
        }).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        self.kind = kind
        text = kind == .progress ? Self.clip(clean,bytes:240) : clean
    }

    private static func clip(_ value:String,bytes:Int) -> String {
        guard value.utf8.count > bytes else { return value }
        var result = ""
        for character in value {
            if result.utf8.count + character.utf8.count > bytes - 3 { break }
            result.append(character)
        }
        return result + "…"
    }

    var needsAlert: Bool {
        kind == .reply || kind == .help
    }

    func islandPreview(hidden: Bool) -> SessionNote {
        if hidden && needsAlert { return SessionNote(kind,"ข้อความใหม่") ?? preview }
        return preview
    }

    var islandText: String {
        if kind == .progress { return "…" }
        let line = preview.text
        return line.count > 10 ? String(line.prefix(9)) + "…" : line
    }

    var preview: SessionNote {
        let compact = text.split(whereSeparator: { $0.isWhitespace }).joined(separator:" ")
        return SessionNote(kind,Self.clip(compact,bytes:240)) ?? self
    }

    func appending(_ fragment: SessionNote) -> SessionNote {
        guard fragment.text != text else { return self }
        return SessionNote(kind,text + "\n" + fragment.text) ?? self
    }

    static func ink(_ body: [String:Any]) -> SessionNote? {
        guard body["type"] as? String == "computer.ink" else { return nil }
        let ink = body["ink"] as? [String:Any] ?? body
        guard let tool = (ink["tool"] ?? body["tool"]) as? String,
              tool.caseInsensitiveCompare("text1") == .orderedSame
                  || tool.caseInsensitiveCompare("text") == .orderedSame else { return nil }
        guard let reply = SessionNote(.reply,(ink["text"] ?? body["text"]) as? String) else { return nil }
        for (prefix,kind) in [("[done]",Kind.done),("[help]",.help)] where reply.text.lowercased().hasPrefix(prefix) {
            return SessionNote(kind,String(reply.text.dropFirst(prefix.count)))
        }
        return reply
    }

    static func label(_ event: [String:Any]) -> SessionNote? {
        guard event["type"] as? String == "computer.label.updated" else { return nil }
        return SessionNote(.progress,event["title"] as? String)
    }
}

struct SavedReply: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let note: SessionNote

    static func insert(_ entry: SavedReply, into items: inout [SavedReply]) -> [UUID] {
        items.removeAll { $0.id == entry.id }
        items.insert(entry,at:0)
        let expired = items.dropFirst(30).map(\.id)
        items.removeLast(expired.count)
        return expired
    }
}

// Keep transient connection status separate from answers and saved history.
enum ControlIssue: String, Codable, Sendable {
    case screen, touch, orientation, safety, silent, muted, interrupted, disconnected, service, confirmation

    var title: String {
        switch self {
        case .screen: "รอภาพหน้าจอ"
        case .touch: "รอการควบคุมสัมผัส"
        case .orientation: "หมุน iPhone เป็นแนวตั้ง"
        case .safety: "กำลังตรวจสอบคำสั่ง"
        case .silent: "ไม่พบเสียงจากไมค์"
        case .muted: "หยุดชั่วคราว · ไมค์ปิดอยู่"
        case .interrupted: "หยุดชั่วคราว · เสียงถูกขัดจังหวะ"
        case .disconnected: "โทรศัพท์หลุดการเชื่อมต่อ"
        case .service: "การเชื่อมต่อขาดหาย"
        case .confirmation: "ต้องการการยืนยัน"
        }
    }

    var hint: String {
        switch self {
        case .screen: "ปลดล็อก iPhone และเปิดหน้าจอทิ้งไว้"
        case .touch: "หากควบคุมไม่กลับมา กรุณาเชื่อมต่อใหม่ใน Skydive"
        case .orientation: "ถือ iPhone ในแนวตั้งเพื่อทำงานต่อ"
        case .safety: "รอสักครู่ให้การตรวจสอบเสร็จสิ้น"
        case .silent: "ตรวจสอบไมโครโฟนและการรับเสียง"
        case .muted: "เปิด Skydive เพื่อเปิดไมค์และทำต่อ"
        case .interrupted: "เปิด Skydive เพื่อทำงานต่อเมื่อเสียงพร้อม"
        case .disconnected: "เปิด Skydive เพื่อเชื่อมต่อ iPhone อีกครั้ง"
        case .service: "ตรวจสอบอินเทอร์เน็ตแล้วเริ่มเซสชันใหม่"
        case .confirmation: "ตรวจสอบการทำงานบนหน้าจอ iPhone ก่อนทำต่อ"
        }
    }
}

struct ControlWait {
    private var candidate: ControlIssue?
    private var since = 0.0
    mutating func update(_ reason: ControlIssue?, now: Double) -> ControlIssue? {
        if reason != candidate {
            candidate = reason
            since = now
        }
        return now - since >= 1.5 ? reason : nil
    }
}
