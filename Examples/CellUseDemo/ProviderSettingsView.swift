import SwiftUI

struct ProviderSettingsView: View {
    @Bindable var settings: ProviderSettings
    @State private var apiKeyInput = ""
    @State private var keyDirty = false
    @State private var showKey = false
    @State private var testing = false
    @State private var testMessage = ""
    @State private var testSucceeded: Bool?
    @State private var saveMessage = ""
    @State private var saveFailed = false

    var body: some View {
        Form {
            Section {
                Picker("โหมดการทำงาน", selection: $settings.mode) {
                    ForEach(SkydiveMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("โหมดการทำงาน")
            } footer: {
                Text(settings.mode.description)
            }

            Section("เลือก Preset") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ProviderPreset.all) { preset in
                            Button {
                                settings.baseURL = preset.baseURL
                                if let first = preset.suggestedModels.first {
                                    settings.model = first
                                }
                                testMessage = ""
                                testSucceeded = nil
                            } label: {
                                Text(preset.name)
                                    .font(.subheadline.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(settings.baseURL.hasPrefix(preset.baseURL) ? .blue : .secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Base URL (OpenAI-compatible)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("https://generativelanguage.googleapis.com/v1beta/openai", text: $settings.baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.subheadline.monospaced())
                }
                if let resolved = settings.resolvedChatCompletionsURL {
                    Text("Endpoint: \(resolved.absoluteString)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else {
                    Text("URL ไม่ถูกต้อง กรุณาระบุขึ้นต้นด้วย https:// หรือ http://")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("API Key")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if settings.hasSavedAPIKey && !keyDirty {
                            Label("บันทึกใน Keychain แล้ว", systemImage: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(.green)
                        }
                    }
                    HStack {
                        if showKey {
                            TextField("ใส่ API Key ของคุณ", text: $apiKeyInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.subheadline.monospaced())
                                .privacySensitive()
                        } else {
                            SecureField(
                                settings.hasSavedAPIKey ? "•••••••• (บันทึกไว้แล้ว พิมพ์เพื่อเปลี่ยน)" : "ใส่ API Key ของคุณ",
                                text: $apiKeyInput
                            )
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                            .privacySensitive()
                        }
                        Button {
                            showKey.toggle()
                        } label: {
                            Image(systemName: showKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showKey ? "ซ่อน API Key" : "แสดง API Key")
                    }
                    .onChange(of: apiKeyInput) { _, _ in
                        keyDirty = true
                        saveMessage = ""
                    }
                }

                HStack {
                    Button {
                        saveKey()
                    } label: {
                        Label("บันทึก API Key", systemImage: "key.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if settings.hasSavedAPIKey {
                        Spacer()
                        Button("ลบ Key", role: .destructive) {
                            clearKey()
                        }
                        .font(.subheadline)
                    }
                }

                if !saveMessage.isEmpty {
                    Text(saveMessage)
                        .font(.caption)
                        .foregroundStyle(saveFailed ? .red : .green)
                }
            } header: {
                Text("การเชื่อมต่อ AI Provider")
            } footer: {
                Text("API Key ถูกเก็บอย่างปลอดภัยใน iOS Keychain และไม่ถูกบันทึกลงประวัติหรือรายงาน")
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Model")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("เช่น gemini-3.8-flash", text: $settings.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.subheadline.monospaced())
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestedModelsForCurrentURL, id: \.self) { modelName in
                            Button(modelName) {
                                settings.model = modelName
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .tint(settings.model == modelName ? .blue : .secondary)
                        }
                    }
                }
            } header: {
                Text("โมเดลที่ใช้")
            } footer: {
                Text("ต้องเป็นโมเดลที่รองรับการอ่านรูปภาพ (Vision) และตอบกลับ JSON")
            }

            Section("พารามิเตอร์ Agent Loop") {
                Stepper("จำนวนรอบสูงสุด: \(settings.maxSteps) รอบ", value: $settings.maxSteps, in: 3...60)
                Stepper("เวลาสูงสุดต่อคำสั่ง: \(settings.timeoutSeconds) วินาที", value: $settings.timeoutSeconds, in: 30...600, step: 30)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("คุณภาพภาพ JPEG")
                        Spacer()
                        Text("\(Int((settings.jpegQuality * 100).rounded()))%")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: $settings.jpegQuality, in: 0.4...0.9, step: 0.05)
                }
                Picker("ขนาดภาพสูงสุด", selection: $settings.maxImageDimension) {
                    Text("768 px (เร็วสุด)").tag(768)
                    Text("1024 px (แนะนำ)").tag(1024)
                    Text("1280 px (คมชัด)").tag(1280)
                }
            }

            Section {
                Button {
                    Task { await runConnectionTest() }
                } label: {
                    HStack {
                        Label("ทดสอบการเชื่อมต่อ API", systemImage: "antenna.radiowaves.left.and.right")
                        Spacer()
                        if testing { ProgressView() }
                    }
                }
                .disabled(testing)

                if !testMessage.isEmpty {
                    Label(testMessage, systemImage: testSucceeded == true ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(testSucceeded == true ? .green : .red)
                }
            } footer: {
                Text("ส่งข้อความสั้นๆ เพื่อตรวจสอบ Base URL, API Key และ Model โดยไม่ส่งภาพหน้าจอ")
            }
        }
        .navigationTitle("ตั้งค่า AI Provider")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            settings.reloadKeyStatus()
        }
    }

    private var suggestedModelsForCurrentURL: [String] {
        if let preset = ProviderPreset.all.first(where: { settings.baseURL.hasPrefix($0.baseURL) }) {
            return preset.suggestedModels
        }
        return ProviderPreset.quickModels
    }

    private func saveKey() {
        do {
            try settings.saveAPIKey(apiKeyInput)
            apiKeyInput = ""
            keyDirty = false
            saveFailed = false
            saveMessage = "บันทึก API Key ลง Keychain เรียบร้อยแล้ว"
        } catch {
            saveFailed = true
            saveMessage = error.localizedDescription
        }
    }

    private func clearKey() {
        do {
            try settings.clearAPIKey()
            apiKeyInput = ""
            keyDirty = false
            saveFailed = false
            saveMessage = "ลบ API Key ออกจาก Keychain แล้ว"
        } catch {
            saveFailed = true
            saveMessage = error.localizedDescription
        }
    }

    private func runConnectionTest() async {
        testing = true
        testMessage = ""
        testSucceeded = nil
        defer { testing = false }

        if keyDirty && !apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveKey()
            if saveFailed {
                testSucceeded = false
                testMessage = saveMessage
                return
            }
        }

        do {
            let snapshot = try settings.snapshot()
            let client = OpenAICompatibleClient(timeout: 20)
            let reply = try await client.testConnection(config: snapshot)
            testSucceeded = true
            testMessage = "เชื่อมต่อสำเร็จ · โมเดลตอบกลับ: \(reply.prefix(40))"
        } catch {
            testSucceeded = false
            testMessage = error.localizedDescription
        }
    }
}
