import Foundation
import Security

enum SkydiveMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case visionAgent = "vision_agent"
    case voiceWebRTC = "voice_webrtc"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .visionAgent: "Vision Agent (OpenAI-compatible)"
        case .voiceWebRTC: "โหมดเสียง (ChatGPT / WebRTC)"
        }
    }

    var shortTitle: String {
        switch self {
        case .visionAgent: "Vision Agent"
        case .voiceWebRTC: "โหมดเสียง"
        }
    }

    var description: String {
        switch self {
        case .visionAgent:
            "พิมพ์สั่งงานผ่าน Dynamic Island / การแจ้งเตือน / Action Button โดยส่งภาพหน้าจอไปที่ API แบบ OpenAI-compatible ที่คุณตั้งค่าเอง"
        case .voiceWebRTC:
            "สั่งงานด้วยเสียงแบบเรียลไทม์ผ่านบัญชี ChatGPT และ WebRTC ตามระบบเดิมของ Skydive"
        }
    }
}

struct ProviderPreset: Identifiable, Sendable {
    let id: String
    let name: String
    let baseURL: String
    let suggestedModels: [String]

    static let all: [ProviderPreset] = [
        ProviderPreset(
            id: "gemini",
            name: "Google Gemini",
            baseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
            suggestedModels: ["gemini-3.8-flash", "gemini-3.5-flash-lite"]
        ),
        ProviderPreset(
            id: "openrouter",
            name: "OpenRouter",
            baseURL: "https://openrouter.ai/api/v1",
            suggestedModels: ["google/gemini-2.5-flash", "openai/gpt-4.1-mini"]
        ),
        ProviderPreset(
            id: "openai",
            name: "OpenAI",
            baseURL: "https://api.openai.com/v1",
            suggestedModels: ["gpt-4.1-mini", "gpt-4o-mini"]
        )
    ]

    static let defaultBaseURL = "https://generativelanguage.googleapis.com/v1beta/openai"
    static let defaultModel = "gemini-3.8-flash"
    static let quickModels = ["gemini-3.8-flash", "gemini-3.5-flash-lite"]
}

struct APIKeyVault: Sendable {
    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "Skydive") + ".provider",
            kSecAttrAccount as String: "apiKey"
        ]
    }

    func read() -> String {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return ""
        }
        return value
    }

    func write(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            try clear()
            return
        }
        let data = Data(trimmed.utf8)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw GlideError("ปลดล็อก iPhone เพื่อบันทึก API Key ลง Keychain")
        }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw GlideError("ไม่สามารถลบ API Key ออกจาก Keychain ได้ กรุณาปลดล็อก iPhone แล้วลองใหม่")
        }
    }
}

struct ProviderSnapshot: Sendable {
    let baseURL: URL
    let apiKey: String
    let model: String
    let maxSteps: Int
    let timeoutSeconds: Int
    let jpegQuality: Double
    let maxImageDimension: Int
}

@MainActor @Observable
final class ProviderSettings {
    private enum Keys {
        static let mode = "skydive.mode"
        static let baseURL = "skydive.provider.baseURL"
        static let model = "skydive.provider.model"
        static let maxSteps = "skydive.provider.maxSteps"
        static let timeoutSeconds = "skydive.provider.timeoutSeconds"
        static let jpegQuality = "skydive.provider.jpegQuality"
        static let maxImageDimension = "skydive.provider.maxImageDimension"
    }

    private let defaults = UserDefaults.standard
    private let vault = APIKeyVault()

    var mode: SkydiveMode {
        didSet { defaults.set(mode.rawValue, forKey: Keys.mode) }
    }
    var baseURL: String {
        didSet { defaults.set(baseURL, forKey: Keys.baseURL) }
    }
    var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }
    var maxSteps: Int {
        didSet { defaults.set(max(3, min(60, maxSteps)), forKey: Keys.maxSteps) }
    }
    var timeoutSeconds: Int {
        didSet { defaults.set(max(30, min(600, timeoutSeconds)), forKey: Keys.timeoutSeconds) }
    }
    var jpegQuality: Double {
        didSet { defaults.set(max(0.35, min(0.95, jpegQuality)), forKey: Keys.jpegQuality) }
    }
    var maxImageDimension: Int {
        didSet { defaults.set(max(512, min(1600, maxImageDimension)), forKey: Keys.maxImageDimension) }
    }

    private(set) var hasSavedAPIKey = false

    init() {
        let savedMode = defaults.string(forKey: Keys.mode).flatMap(SkydiveMode.init(rawValue:)) ?? .visionAgent
        mode = savedMode
        let savedURL = defaults.string(forKey: Keys.baseURL)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        baseURL = savedURL.isEmpty ? ProviderPreset.defaultBaseURL : savedURL
        let savedModel = defaults.string(forKey: Keys.model)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        model = savedModel.isEmpty ? ProviderPreset.defaultModel : savedModel
        let storedSteps = defaults.integer(forKey: Keys.maxSteps)
        maxSteps = storedSteps == 0 ? 25 : max(3, min(60, storedSteps))
        let storedTimeout = defaults.integer(forKey: Keys.timeoutSeconds)
        timeoutSeconds = storedTimeout == 0 ? 180 : max(30, min(600, storedTimeout))
        let storedQuality = defaults.object(forKey: Keys.jpegQuality) as? Double
        jpegQuality = storedQuality.map { max(0.35, min(0.95, $0)) } ?? 0.70
        let storedDimension = defaults.integer(forKey: Keys.maxImageDimension)
        maxImageDimension = storedDimension == 0 ? 1024 : max(512, min(1600, storedDimension))
        hasSavedAPIKey = !vault.read().isEmpty
    }

    func reloadKeyStatus() {
        hasSavedAPIKey = !vault.read().isEmpty
    }

    func currentAPIKey() -> String {
        let key = vault.read()
        hasSavedAPIKey = !key.isEmpty
        return key
    }

    func saveAPIKey(_ key: String) throws {
        try vault.write(key)
        hasSavedAPIKey = !vault.read().isEmpty
    }

    func clearAPIKey() throws {
        try vault.clear()
        hasSavedAPIKey = false
    }

    var resolvedChatCompletionsURL: URL? {
        Self.resolveChatCompletionsURL(from: baseURL)
    }

    static func resolveChatCompletionsURL(from raw: String) -> URL? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        if !trimmed.lowercased().hasSuffix("/chat/completions") {
            trimmed += "/chat/completions"
        }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil else {
            return nil
        }
        return url
    }

    var isConfigured: Bool {
        resolvedChatCompletionsURL != nil
            && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && hasSavedAPIKey
    }

    func snapshot() throws -> ProviderSnapshot {
        guard let url = resolvedChatCompletionsURL else {
            throw GlideError("Base URL ไม่ถูกต้อง กรุณาตรวจสอบในหน้าตั้งค่า AI Provider")
        }
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanModel.isEmpty else {
            throw GlideError("กรุณาระบุชื่อโมเดลในหน้าตั้งค่า AI Provider")
        }
        let key = currentAPIKey().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw GlideError("ยังไม่ได้บันทึก API Key กรุณาตั้งค่าในหน้า AI Provider")
        }
        return ProviderSnapshot(
            baseURL: url,
            apiKey: key,
            model: cleanModel,
            maxSteps: maxSteps,
            timeoutSeconds: timeoutSeconds,
            jpegQuality: jpegQuality,
            maxImageDimension: maxImageDimension
        )
    }
}
