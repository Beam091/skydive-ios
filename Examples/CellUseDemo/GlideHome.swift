import SwiftUI
import SafariServices
import UniformTypeIdentifiers

private struct ApprovalPage: Identifiable {
    let url: URL
    let id = UUID()
}

private struct ApprovalBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

struct GlideHome: View {
    private let center = SkydiveCommandCenter.shared
    @State private var model = SkydiveCommandCenter.shared.model
    @State private var settings = SkydiveCommandCenter.shared.settings
    @State private var agent = SkydiveCommandCenter.shared.agentRunner
    @State private var account = GlideAccount()
    @State private var live = GlideLive()
    @AppStorage("glide.connectedOnce") private var returning = false
    @State private var reconnect: Task<Void, Never>?
    private var canStart: Bool { returning || model.phoneReady }
    @State private var login: Task<Void, Never>?
    @State private var showSettings = false
    @State private var openProviderDirectly = false
    @State private var setup = false
    @State private var authorize = false
    @State private var page: ApprovalPage?
    @State private var usingCode = false
    @State private var copied = false
    @AppStorage("skydive.shareConsent.v2") private var shareConsent = false
    @State private var share = false
    @State private var problem = ""
    @State private var showReply = false
    @State private var inbox = ReplyInbox.shared
    @State private var commandText = ""
    @FocusState private var commandFocused: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric private var orbSize = 152.0
    private let ink = Color(red: 0.09, green: 0.16, blue: 0.26)
    private let blue = Color(red: 0.14, green: 0.35, blue: 0.88)

    private var isVisionMode: Bool { settings.mode == .visionAgent }
    private var anySessionActive: Bool { agent.sessionActive || live.active }
    private var anyBusy: Bool { reconnect != nil || agent.connecting || account.busy }

    private var title: String {
        if isVisionMode {
            if agent.connecting { return "กำลังเชื่อมต่อ…" }
            if agent.runningTask { return "กำลังทำงาน (\(agent.stepCount)/\(agent.maxSteps))" }
            if agent.sessionActive {
                if let note = agent.latestReply {
                    return note.kind == .done ? "เสร็จแล้ว" : (note.kind == .help ? "ต้องการความช่วยเหลือ" : "คำตอบ")
                }
                return "พร้อมรับคำสั่ง"
            }
            if !settings.isConfigured { return "ตั้งค่า AI Provider" }
            return canStart ? "พร้อมใช้งานแล้ว" : "เชื่อมต่อ iPhone"
        }

        if reconnect != nil { return "กำลังเตรียมพร้อม…" }
        if live.connected {
            if let issue = live.issue { return issue.title }
            if live.paused { return "หยุดชั่วคราว" }
            if live.quietInput { return "ไม่พบเสียงจากไมค์" }
            if let note = live.note {
                switch note.kind {
                case .reply: return "คำตอบ"
                case .done: return "เสร็จแล้ว"
                case .help: return "ต้องการความช่วยเหลือ"
                case .progress: return "กำลังทำงาน"
                }
            }
            return live.audioReady ? "กำลังฟัง" : "กำลังเชื่อมต่อ…"
        }
        if live.active { return "กำลังเชื่อมต่อ…" }
        if account.busy { return account.code.isEmpty ? "กำลังเชื่อมต่อ…" : "อนุมัติบน OpenAI" }
        if !account.signedIn { return "คุยกับ iPhone ของคุณ" }
        return canStart ? "พร้อมเริ่มหรือยัง?" : "เชื่อมต่อ iPhone"
    }

    private var subtitle: String {
        if isVisionMode {
            if agent.connecting { return "ถือ iPhone ในแนวตั้งขณะกำลังเชื่อมต่อ" }
            if agent.runningTask {
                return agent.statusText.isEmpty ? agent.currentGoal : agent.statusText
            }
            if agent.sessionActive {
                return agent.latestReply?.text ?? (agent.statusText.isEmpty ? "กดปุ่ม \"สั่งงาน\" บน Dynamic Island หรือใช้ Action Button" : agent.statusText)
            }
            if !settings.isConfigured {
                return "ระบุ Base URL, API Key และ Model เพื่อเริ่มสั่งงานผ่าน Vision Agent"
            }
            return canStart
                ? "กดเริ่มเพื่อเปิด Dynamic Island และสั่งงาน AI บนแอปอื่นได้ทันที"
                : "ตั้งค่าการจับภาพหน้าจอและควบคุมสัมผัสภายในเครื่องก่อนเริ่ม"
        }

        if reconnect != nil { return "ถือ iPhone ในแนวตั้งขณะ Skydive กำลังเชื่อมต่อ" }
        if let issue = live.issue { return issue.hint }
        if live.active { return live.quietInput || live.paused ? live.message : live.note?.text ?? live.message }
        if account.busy {
            if account.code.isEmpty { return "ดำเนินการลงชื่อเข้าใช้ OpenAI ให้เสร็จสิ้น" }
            return copied ? "วางรหัสบนหน้า OpenAI แล้วกดอนุมัติ จากนั้นแตะเสร็จสิ้น" : "คัดลอกรหัสและเปิดหน้า OpenAI ได้ในแตะเดียว"
        }
        if !account.signedIn { return "ใช้เสียงควบคุมแอปต่างๆ หรือสลับเป็น Vision Agent ในตั้งค่า" }
        return canStart ? "การเริ่มเซสชันจะแชร์หน้าจอและไมโครโฟนให้ OpenAI" : "ตั้งค่าการจับภาพหน้าจอและควบคุมสัมผัส"
    }

    private var actionTitle: String {
        if isVisionMode {
            if agent.connecting { return "กำลังเชื่อมต่อ…" }
            if agent.sessionActive { return "หยุดเซสชัน" }
            if !settings.isConfigured { return "ตั้งค่า AI Provider" }
            return canStart ? "เริ่มเซสชัน" : "ตั้งค่าควบคุมโทรศัพท์"
        }
        if reconnect != nil { return "ยกเลิก" }
        if live.active { return "หยุดเซสชัน" }
        if account.busy { return "ยกเลิกการเข้าสู่ระบบ" }
        if !account.signedIn { return "เชื่อมต่อ ChatGPT" }
        return canStart ? "เริ่มเซสชัน" : "ตั้งค่าควบคุมโทรศัพท์"
    }

    private func handleShortcut() {
        guard phase == .active else { return }
        if let queuedCommand = SkydiveLaunch.shared.consumeCommand() {
            _ = SkydiveLaunch.shared.consume()
            settings.mode = .visionAgent
            if settings.isConfigured && canStart {
                agent.runCommand(queuedCommand, model: model, settings: settings)
            } else if !settings.isConfigured {
                openProviderDirectly = true
                showSettings = true
            } else {
                setup = true
            }
            return
        }
        guard SkydiveLaunch.shared.consume() else { return }
        guard !anySessionActive, !anyBusy, !setup, !authorize,
              !share, !inbox.presented, page == nil else { return }
        if showSettings {
            showSettings = false
            problem = "ปิดหน้าตั้งค่าแล้ว กดเริ่มเซสชันเมื่อพร้อม"
            return
        }
        if isVisionMode {
            startVisionSession()
        } else {
            account.restoreIfNeeded()
            beginVoiceSharing()
        }
    }

    private func beginVoiceSharing() {
        if !account.signedIn { usingCode = false; authorize = true }
        else if !canStart { setup = true }
        else if shareConsent { startVoiceSession() }
        else { share = true }
    }

    private func startVisionSession() {
        problem = ""
        guard settings.isConfigured else {
            openProviderDirectly = true
            showSettings = true
            return
        }
        guard canStart else {
            setup = true
            return
        }
        Task {
            await agent.startSession(model: model, settings: settings)
            if !agent.lastError.isEmpty {
                problem = agent.lastError
            }
        }
    }

    private func startVoiceSession() {
        guard reconnect == nil, !live.active, account.signedIn else { return }
        problem = ""
        let tap = ProcessInfo.processInfo.systemUptime
        reconnect = Task { @MainActor in
            defer { reconnect = nil }
            do {
                guard !Task.isCancelled else { return }
                let meter = Task { await account.usage() }
                do { try await model.restorePhone() }
                catch { meter.cancel(); throw error }
                guard !Task.isCancelled, phase == .active, !model.backgrounded, account.signedIn else {
                    meter.cancel()
                    if !model.closing { await model.stop() }
                    return
                }
                live.start(model, account, meter: meter, tappedAt: tap)
            } catch {
                guard !Task.isCancelled else { return }
                switch error as? GlideReconnectError {
                case .pairing, .choose: setup = true
                case .tunnel: problem = "ไม่สามารถเปิด Local VPN ของ Skydive ได้ หากมี VPN อื่นเปิดอยู่กรุณาปิดชั่วคราว"
                case .network: problem = "กรุณาตรวจสอบ Wi-Fi และสิทธิ์ Local Network ของ Skydive แล้วลองใหม่"
                case .portrait: problem = "ถือ iPhone ในแนวตั้งแล้วกดเริ่มใหม่อีกครั้ง"
                case .busy: problem = "ระบบควบคุมโทรศัพท์กำลังทำงานอยู่ กรุณารอสักครู่"
                default:
                    switch model.lastFailure {
                    case .needsPairing, .corruptPairingRecord, .peerAuthenticationFailed:
                        problem = "ยืนยันการจับคู่ไม่สำเร็จ เปิด ตั้งค่า → ควบคุมโทรศัพท์ เพื่อจับคู่ใหม่"
                    case .developerModeDisabled: problem = "กรุณาเปิด Developer Mode ใน ตั้งค่า → ความเป็นส่วนตัวและความปลอดภัย"
                    case .deviceLocked: problem = "กรุณาปลดล็อก iPhone แล้วลองใหม่"
                    default: problem = "ไม่สามารถเชื่อมต่อ iPhone ได้ ตรวจสอบ Wi-Fi แล้วกดเริ่มเพื่อลองใหม่"
                    }
                }
            }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 690 || textSize >= .xxLarge
            let isAnimating = isVisionMode ? (agent.runningTask || agent.sessionActive) : live.streaming
            let activeReply = isVisionMode ? agent.latestReply : live.note
            let content = VStack(spacing: 0) {
                HStack(spacing: 7) {
                    Image("SkydiveMark").resizable().frame(width: 23, height: 23)
                    Text("Skydive")
                }
                .font(.title2.bold())
                .padding(.top, compact ? 16 : 26)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    if isVisionMode || account.signedIn || !inbox.items.isEmpty {
                        Button { inbox.open() } label: {
                            Image(systemName: "bubble.left.and.text.bubble.right").font(.title3).padding(12)
                        }
                        .accessibilityLabel("ประวัติคำตอบ")
                        .padding(.top, 14)
                        .disabled(reconnect != nil)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Button {
                        openProviderDirectly = false
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape").font(.title3).padding(12)
                    }
                    .accessibilityLabel("ตั้งค่า")
                    .padding(.top, 14)
                    .disabled(anySessionActive || anyBusy)
                }

                Button {
                    openProviderDirectly = true
                    showSettings = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isVisionMode ? "sparkles" : "waveform")
                            .font(.caption2)
                        Text(isVisionMode ? "Vision Agent · \(settings.model)" : "โหมดเสียง · ChatGPT")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.75), in: Capsule())
                    .overlay(Capsule().strokeBorder(blue.opacity(0.16), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(anySessionActive || anyBusy)
                .padding(.top, 8)

                Spacer(minLength: compact ? 10 : 24)
                let d = min(orbSize, geo.size.width * 0.44, geo.size.height * (compact ? 0.14 : 0.22))
                SkydiveBloom(
                    size: d,
                    listening: isAnimating,
                    visible: !setup && !showSettings && page == nil && !share && !authorize
                )
                .scaleEffect(reduceMotion ? 1 : (isAnimating ? 1.05 : (anySessionActive || anyBusy ? 0.96 : 1)))
                .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.19), value: isAnimating)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: anySessionActive || anyBusy)

                Text(title)
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.5)
                    .padding(.top, compact ? 14 : 30)
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: title)

                Text(verbatim: subtitle)
                    .lineLimit(activeReply == nil ? 4 : 3)
                    .privacySensitive(activeReply != nil)
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: subtitle)
                    .font(.body)
                    .lineSpacing(3)
                    .foregroundStyle(ink.opacity(0.73))
                    .frame(maxWidth: 330)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                if let note = activeReply, isVisionMode || !live.quietInput {
                    Button("อ่านข้อความเต็ม") {
                        if let saved = inbox.items.first, saved.note == note { inbox.open(saved.id) }
                        else { showReply = true }
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.top, 6)
                }

                if isVisionMode && agent.sessionActive {
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            TextField("พิมพ์คำสั่งให้ AI…", text: $commandText, axis: .vertical)
                                .lineLimit(1...3)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
                                .focused($commandFocused)
                                .multilineTextAlignment(.leading)

                            Button {
                                let text = commandText.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !text.isEmpty else { return }
                                commandFocused = false
                                commandText = ""
                                agent.runCommand(text, model: model, settings: settings)
                            } label: {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.system(size: 34))
                                    .foregroundStyle(commandText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .gray.opacity(0.4) : blue)
                            }
                            .disabled(commandText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityLabel("ส่งคำสั่ง")
                        }
                        HStack(spacing: 10) {
                            Button {
                                CommandNotifications.shared.sendCommandPrompt(
                                    status: "ดึงลงหรือกดค้างที่แบนเนอร์นี้เพื่อพิมพ์คำสั่งส่งให้ AI"
                                )
                            } label: {
                                Label("ยิงแจ้งเตือนสั่งงาน", systemImage: "bell.badge")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(.white.opacity(0.85), in: Capsule())
                            }
                            .buttonStyle(.plain)

                            if agent.runningTask {
                                Button {
                                    agent.cancelCurrentTask()
                                } label: {
                                    Label("ยกเลิกงาน", systemImage: "xmark.circle")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(.white.opacity(0.85), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: 380)
                    .padding(.top, 18)
                }

                if !isVisionMode {
                    if !account.code.isEmpty {
                        Text(account.code).font(.title2.monospaced().bold()).privacySensitive().padding(.vertical, 14)
                        Button {
                            UIPasteboard.general.setItems(
                                [[UTType.utf8PlainText.identifier: account.code]],
                                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)]
                            )
                            copied = true
                            page = ApprovalPage(url: URL(string: "https://auth.openai.com/codex/device")!)
                        } label: {
                            Label("คัดลอกรหัส & เปิด OpenAI", systemImage: "doc.on.doc")
                        }.buttonStyle(.borderedProminent)
                    } else if account.busy {
                        ProgressView().padding(.top, 16)
                    }
                    if live.connected {
                        Button {
                            if live.paused { live.resumeFromButton(model) } else { live.pause() }
                        } label: {
                            Label(
                                live.needsUnmute ? "เปิดไมค์และทำต่อ" : live.paused ? "ทำต่อ" : "พักชั่วคราว",
                                systemImage: live.paused ? "play.fill" : "pause.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 20)
                            .frame(minHeight: 46)
                            .background(.white.opacity(0.85), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 22)
                    }
                }

                if !anySessionActive && !anyBusy {
                    if !problem.isEmpty {
                        Text(problem).font(.subheadline).foregroundStyle(.red).padding(.top, 14)
                    } else if !isVisionMode && !live.message.isEmpty && account.signedIn {
                        Text(live.message).font(.subheadline).foregroundStyle(.secondary).padding(.top, 14)
                    }
                }

                Spacer(minLength: compact ? 14 : 30)

                Button {
                    commandFocused = false
                    if isVisionMode {
                        if agent.sessionActive { agent.stopSession() }
                        else if !agent.connecting { startVisionSession() }
                    } else {
                        if let reconnect { reconnect.cancel() }
                        else if live.active { live.stop() }
                        else if account.busy { login?.cancel() }
                        else { beginVoiceSharing() }
                    }
                } label: {
                    HStack(spacing: 10) {
                        if anySessionActive {
                            Image(systemName: "stop.fill")
                        } else if isVisionMode && agent.connecting {
                            ProgressView().tint(.white)
                        } else if isVisionMode && settings.isConfigured && canStart {
                            Image(systemName: "sparkles").font(.title3.weight(.semibold))
                        } else if !isVisionMode && reconnect == nil && !account.busy && account.signedIn && canStart {
                            Image(systemName: "waveform").font(.title3.weight(.semibold))
                        }
                        Text(actionTitle).font(.headline)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 15)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: anySessionActive
                                        ? [Color(red: 0.85, green: 0.17, blue: 0.23), Color(red: 0.72, green: 0.08, blue: 0.17)]
                                        : [Color(red: 0.07, green: 0.42, blue: 0.92), blue, Color(red: 0.18, green: 0.23, blue: 0.78)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(Capsule().strokeBorder(.white.opacity(0.24), lineWidth: 1))
                            .shadow(color: (anySessionActive ? Color.red : blue).opacity(0.20), radius: 14, y: 7)
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isVisionMode && agent.connecting)
                .frame(maxWidth: 380)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: anySessionActive)

                if !isVisionMode && !account.busy && !account.signedIn {
                    Button("เข้าสู่ระบบด้วยรหัสแทน") { usingCode = true; authorize = true }
                        .font(.subheadline)
                        .padding(.top, 14)
                }

                if live.streaming {
                    Label("กำลังแชร์หน้าจอและไมโครโฟนให้ OpenAI", systemImage: "dot.radiowaves.left.and.right")
                        .font(.footnote)
                        .foregroundStyle(ink.opacity(0.75))
                        .padding(.top, 16)
                } else if agent.sessionActive {
                    Label("สลับไปแอปอื่นได้เลย แล้วสั่งงานผ่าน Dynamic Island", systemImage: "hand.tap")
                        .font(.footnote)
                        .foregroundStyle(ink.opacity(0.75))
                        .padding(.top, 14)
                } else if !anySessionActive && canStart && !anyBusy {
                    Text(isVisionMode ? "รองรับภาษาไทย · คัดลอกและวางข้อความอัตโนมัติ" : "หยุดหรือพักได้ตลอดเวลา")
                        .font(.footnote)
                        .foregroundStyle(ink.opacity(0.67))
                        .padding(.top, 14)
                }

                Color.clear.frame(height: compact ? 10 : 24).accessibilityHidden(true)
            }
            .padding(.horizontal, 24)

            if textSize.isAccessibilitySize {
                ScrollView { content.frame(minHeight: geo.size.height) }
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(ink)
        .tint(blue)
        .background(
            LinearGradient(
                colors: [Color(red: 0.88, green: 0.94, blue: 1), Color(red: 0.98, green: 0.99, blue: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
        .preferredColorScheme(.light)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.75), trigger: live.connected) { was, now in !was && now }
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.85), trigger: live.connected) { was, now in was && !now }
        .onAppear {
            center.install()
            center.onStopVoiceSession = {
                if live.active { live.stop() }
            }
        }
        .onChange(of: live.note) { _, note in if !isVisionMode && note == nil { showReply = false } }
        .onChange(of: account.signedIn) { _, signedIn in
            if !signedIn && !isVisionMode { inbox.presented = false }
        }
        .sheet(isPresented: $inbox.presented) { ReplyHistory(live: live, inbox: inbox) }
        .sheet(isPresented: $showReply) {
            NavigationStack {
                ScrollView {
                    Text(verbatim: (isVisionMode ? agent.latestReply?.text : live.note?.text) ?? "")
                        .privacySensitive()
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle("คำตอบจาก Skydive")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("เสร็จสิ้น") { showReply = false } }
                .safeAreaInset(edge: .bottom) {
                    if anySessionActive {
                        Button("หยุดเซสชัน", role: .destructive) {
                            center.stopAll()
                            showReply = false
                        }
                        .padding()
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSettings) {
            SkydiveSettings(
                model: model,
                settings: settings,
                account: account,
                diagnostics: live.diagnostics,
                openProviderImmediately: openProviderDirectly
            )
            .onDisappear {
                openProviderDirectly = false
                settings.reloadKeyStatus()
                if !account.signedIn && !isVisionMode { problem = "" }
            }
        }
        .sheet(isPresented: $setup) {
            NavigationStack {
                PhoneSetup(model: model)
            }
        }
        .onChange(of: account.browserURL) { _, url in
            page = url.map { ApprovalPage(url: $0) }
        }
        .onChange(of: account.busy) { _, busy in
            if !busy { page = nil }
        }
        .sheet(item: $page, onDismiss: {
            if account.browserURL != nil { login?.cancel() }
        }) { browser in
            ApprovalBrowser(url: browser.url).ignoresSafeArea()
        }
        .alert("เชื่อมต่อ ChatGPT?", isPresented: $authorize) {
            Button("ดำเนินการต่อ") {
                problem = ""
                login = Task {
                    copied = false
                    do {
                        if usingCode { try await account.login() }
                        else { try await account.browserLogin() }
                    } catch {
                        if !Task.isCancelled { problem = error.localizedDescription }
                    }
                }
            }
            Button("ยกเลิก", role: .cancel) {}
        } message: {
            Text("ลงชื่อเข้าใช้ผ่านหน้า OpenAI (อาจแสดงสิทธิ์ Codex) แอปนี้เป็นโปรเจกต์ส่วนตัวและเก็บข้อมูลลงชื่อเข้าใช้ไว้ใน Keychain ของ iPhone")
        }
        .alert("แชร์หน้าจอและไมโครโฟน?", isPresented: $share) {
            Button("เริ่มฟัง") { shareConsent = true; startVoiceSession() }
            Button("ยกเลิก", role: .cancel) {}
        } message: {
            Text("เมื่อเริ่มเซสชัน ระบบจะส่งภาพหน้าจอและเสียงไมโครโฟน (รวมถึงการแจ้งเตือนที่ปรากฏ) ให้ OpenAI จนกว่าคุณจะกดพักหรือหยุด")
        }
        .onChange(of: SkydiveLaunch.shared.pending, initial: true) { _, _ in handleShortcut() }
        .onChange(of: phase) { _, phase in
            if phase == .background {
                reconnect?.cancel()
                live.background(true)
                agent.setBackgrounded(true)
            }
            if phase == .active {
                account.restoreIfNeeded()
                live.background(false)
                agent.setBackgrounded(false)
                settings.reloadKeyStatus()
            }
            model.sceneChanged(isBackground: phase == .background, streamingAudio: live.streaming || agent.sessionActive)
            if phase == .active { handleShortcut() }
        }
    }
}

private struct SkydiveSettings: View {
    let model: ProbeModel
    @Bindable var settings: ProviderSettings
    let account: GlideAccount
    let diagnostics: GlideDiagnostics
    var openProviderImmediately = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage("skydive.shareConsent.v2") private var consent = false
    @AppStorage("launch.disabled") private var launchDisabled = false
    @AppStorage("launch.alarmRoutine") private var alarmRoutine = false
    @State private var checkingPhone = false
    @State private var screenCheck = ""
    @State private var confirmSignOut = false
    @State private var logoutError = false
    @State private var destination: Destination?
    @State private var navPath: [String] = []

    private enum Destination: String, Identifiable {
        case phone, usage
        var id: String { rawValue }
    }

    private func runPhoneCheck() async {
        defer { checkingPhone = false }
        screenCheck = "กำลังทดสอบการจับภาพหน้าจอ…"
        do {
            try await model.restorePhone()
            try Task.checkCancellation()
            screenCheck = "การจับภาพหน้าจอใช้งานได้ปกติ"
        } catch {
            screenCheck = "ไม่สามารถเชื่อมต่อได้ กรุณาตรวจสอบเมนู ควบคุมโทรศัพท์"
        }
        if !model.closing && (model.hasSession || model.connecting) { await model.stop() }
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            Form {
                Section {
                    Picker("โหมดหลัก", selection: $settings.mode) {
                        ForEach(SkydiveMode.allCases) { mode in
                            Text(mode.shortTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    NavigationLink(value: "provider") {
                        HStack {
                            Label("ตั้งค่า AI Provider", systemImage: "cpu")
                            Spacer()
                            if settings.isConfigured {
                                Text(settings.model)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text("ยังไม่ครบ")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                } header: {
                    Text("โหมด AI และผู้ให้บริการ")
                } footer: {
                    Text(settings.mode.description)
                }

                Section {
                    Button { destination = .phone } label: {
                        Label("ควบคุมโทรศัพท์", systemImage: "iphone")
                    }
                    NavigationLink {
                        Form {
                            Section("วิธีใช้ Action Button สั่งงานด่วน") {
                                Text("1. เปิด ตั้งค่า iPhone → ปุ่มแอ็กชัน (Action Button)")
                                Text("2. ปัดไปที่ คำสั่งลัด (Shortcut) แล้วแตะเลือกคำสั่งลัด")
                                Text("3. ค้นหา \"สั่งงาน Skydive\" เพื่อเปิดกล่องพิมพ์คำสั่งลอยทับแอปปัจจุบัน")
                                Text("   (หรือเลือก \"เริ่ม Skydive\" เพื่อเปิดแอปและเริ่มเซสชัน)")
                            }
                            Section("วิธีสั่งงานผ่าน Dynamic Island") {
                                Text("1. กดค้างที่ Dynamic Island ระหว่างเซสชันทำงานอยู่")
                                Text("2. แตะปุ่ม \"สั่งงาน\" จะมีการแจ้งเตือนเด้งขึ้นมา")
                                Text("3. ดึงลงหรือกดค้างที่แบนเนอร์ → พิมพ์คำสั่ง → กด \"ส่งให้ AI\"")
                            }
                        }
                        .navigationTitle("ปุ่ม Action Button")
                    } label: {
                        Label("ปุ่ม Action Button & Shortcut", systemImage: "button.vertical.left.press")
                    }
                    NavigationLink { MicrophoneCheck() } label: {
                        Label("ทดสอบไมโครโฟน", systemImage: "mic")
                    }
                    Button { destination = .usage } label: {
                        Label("การใช้งานและประวัติ", systemImage: "chart.bar")
                    }
                }

                Section {
                    Toggle("เปิดแอปโดยตรง", isOn: Binding(get: { !launchDisabled }, set: { launchDisabled = !$0 }))
                    if !launchDisabled {
                        Toggle("ใช้ทางลัดนาฬิกาปลุก (Skydive Alarms)", isOn: $alarmRoutine)
                    }
                } footer: {
                    if alarmRoutine && !launchDisabled {
                        Text("เปิดให้ Skydive เรียกคำสั่งลัด Skydive Alarms ได้หนึ่งครั้งต่อเซสชัน")
                    } else if !launchDisabled {
                        Text("Clock, Spotify และ Maps สามารถเปิดได้โดยไม่ต้องค้นหาผ่าน Spotlight")
                    }
                }

                ReplyPreferences()

                Section {
                    Button { checkingPhone = true } label: {
                        HStack {
                            Label("ทดสอบการจับภาพหน้าจอ", systemImage: "checkmark.circle")
                            Spacer()
                            if checkingPhone { ProgressView() }
                        }
                    }
                    if !screenCheck.isEmpty {
                        Label(screenCheck, systemImage: "iphone").font(.subheadline)
                    }
                } footer: {
                    Text("ทดสอบการจับภาพผ่าน Local VPN บนเครื่องนี้ โดยไม่ส่งข้อมูลไปยัง API ภายนอก")
                }

                if account.signedIn {
                    if consent {
                        Section {
                            Button("ถามยืนยันก่อนแชร์หน้าจอในครั้งถัดไป") { consent = false }
                        } footer: {
                            Text("สำหรับการแชร์หน้าจอและไมโครโฟนในโหมดเสียง (ChatGPT / WebRTC)")
                        }
                    }
                    Section {
                        Button("ออกจากระบบ ChatGPT", role: .destructive) { confirmSignOut = true }
                    }
                }

                Section {
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
                    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
                    LabeledContent("Skydive", value: "\(version) (build \(build))")
                } footer: {
                    Text("โปรเจกต์ส่วนตัว · ต่อยอดจาก JuanQuenga/skydive-ios")
                }
            }
            .navigationDestination(for: String.self) { value in
                if value == "provider" {
                    ProviderSettingsView(settings: settings)
                }
            }
            .disabled(checkingPhone)
            .interactiveDismissDisabled(checkingPhone)
            .task(id: checkingPhone) { if checkingPhone { await runPhoneCheck() } }
            .navigationTitle("ตั้งค่า")
            .toolbar { Button("เสร็จสิ้น") { dismiss() }.disabled(checkingPhone) }
            .onAppear {
                if openProviderImmediately && navPath.isEmpty {
                    navPath = ["provider"]
                }
            }
            .sheet(item: $destination) { item in
                switch item {
                case .phone: NavigationStack { PhoneSetup(model: model) }
                case .usage: RunDetails(diagnostics: diagnostics, account: account)
                }
            }
            .confirmationDialog("ออกจากระบบ ChatGPT หรือไม่?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("ออกจากระบบ", role: .destructive) {
                    do { try account.logout(); consent = false; dismiss() }
                    catch { logoutError = true }
                }
            }
            .alert("ไม่สามารถออกจากระบบได้", isPresented: $logoutError) {
                Button("ตกลง", role: .cancel) {}
            } message: { Text("ปลดล็อก iPhone แล้วลองใหม่อีกครั้ง") }
        }
        .multilineTextAlignment(.leading)
    }
}

private struct RunDetails: View {
    let diagnostics: GlideDiagnostics
    let account: GlideAccount
    @State private var usage: AccountUsage?
    @State private var loading = true
    @State private var measuring = true
    @State private var history: [GlideReport] = []
    @State private var selected = 0
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false

    private func label(_ index: Int) -> String {
        let stamp = history[index].startedAt?.formatted(date: .abbreviated, time: .standard) ?? "รอบก่อนหน้า"
        return index == 0 ? "ล่าสุด · " + stamp : stamp
    }

    var body: some View {
        NavigationStack {
            List {
                if account.signedIn {
                    Section("โควตาบัญชี ChatGPT") {
                        if let usage {
                            ForEach(usage.windows.indices, id: \.self) { i in
                                let window = usage.windows[i]
                                VStack(alignment: .leading, spacing: 5) {
                                    LabeledContent(window.label, value: "เหลือ " + window.remaining)
                                    ProgressView(value: 100 - window.used_percent, total: 100)
                                    Text("รีเซ็ต " + Date(timeIntervalSince1970: Double(window.reset_at)).formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } else if loading { ProgressView() }
                        else { Text("ไม่สามารถดึงโควตาได้ ดึงลงเพื่อลองใหม่") }
                    }
                }
                if history.indices.contains(selected) {
                    let run = history[selected]
                    Section("ประวัติเซสชัน") {
                        Picker("รอบการทำงาน", selection: $selected) {
                            ForEach(history.indices, id: \.self) { i in Text(label(i)).tag(i) }
                        }.pickerStyle(.navigationLink)
                        if let build = run.build { LabeledContent("Build", value: build) }
                        LabeledContent("คำสั่งที่ทำงานสำเร็จ", value: String(run.accepted))
                        LabeledContent("คำสั่งที่ถูกปฏิเสธ", value: String(run.declined))
                        if let last = run.performance?.lastInputMs {
                            LabeledContent("เวลาหลังคำสั่งล่าสุด", value: String(format: "%.1f วิ", Double(max(0, run.durationMs - last)) / 1000))
                        }
                        if let timeouts = run.performance?.navigationTimeouts {
                            LabeledContent("หมดเวลารอหน้าจออัปเดต", value: String(timeouts))
                        }
                    }

                    Section {
                        LabeledContent("เวลาแชร์หน้าจอ", value: "\(run.sharingMs / 1000) วิ")
                        if let changes = run.usageChange, !changes.isEmpty {
                            ForEach(changes.indices, id: \.self) { i in
                                let change = changes[i]
                                let windowLabel = change.seconds == 604800 ? "รายสัปดาห์" : "\(change.seconds / 3600) ชั่วโมง"
                                LabeledContent(windowLabel, value: change.points == 0 ? "ไม่เปลี่ยนแปลง" : String(format: "ใช้ไป %.2f%%", change.points))
                            }
                        } else if measuring && selected == 0 {
                            Text("กำลังตรวจสอบการเปลี่ยนแปลงโควตา…").foregroundStyle(.secondary)
                        } else {
                            Text("ยังไม่มีข้อมูลเปรียบเทียบ").foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("การใช้งานโดยประมาณ")
                    }

                    Section("ข้อมูลเซสชัน") {
                        LabeledContent("สาเหตุที่จบ", value: run.end?.rawValue ?? "ไม่สมบูรณ์")
                        LabeledContent("ระยะเวลา", value: "\(run.durationMs / 1000) วิ")
                        LabeledContent("FPS ภาพหน้าจอ", value: String(format: "%.1f", run.fps))
                        LabeledContent("อายุภาพเฉลี่ย", value: "\(run.meanFrameAgeMs) ms")
                        LabeledContent("จำนวนครั้งที่ค้าง", value: String(run.stalls))
                    }

                    Section("ไทม์ไลน์ (ใหม่สุดก่อน)") {
                        if run.omitted > 0 { Text("ละเว้นรายการก่อนหน้า \(run.omitted) รายการ") }
                        ForEach(run.actions.indices.reversed(), id: \.self) { i in
                            RunEventRow(action: run.actions[i])
                        }
                    }

                    Section {
                        Button("ลบประวัติทั้งหมด", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("ลบรายงานเซสชันทั้งหมดบนเครื่องนี้หรือไม่?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("ลบรายงานทั้งหมด", role: .destructive) {
                                    do { try diagnostics.delete(); dismiss() } catch { failed = true }
                                }
                            }
                        if failed { Text("ไม่สามารถลบรายงานได้") }
                    } footer: {
                        Text("เก็บรายงานล่าสุด 20 รอบบนเครื่องนี้โดยไม่เก็บภาพหน้าจอ เสียง หรือข้อความที่พิมพ์")
                    }
                } else {
                    Text("ยังไม่มีรายงานประวัติการใช้งาน")
                }
            }
            .navigationTitle("การใช้งานและประวัติ")
            .task {
                history = diagnostics.history()
                if account.signedIn { usage = await account.usage() }
                loading = false
                await diagnostics.waitForUsage()
                history = diagnostics.history()
                measuring = false
            }
            .refreshable {
                if account.signedIn { usage = await account.usage() }
            }
            .toolbar { Button("เสร็จสิ้น") { dismiss() } }
        }
    }
}

private struct RunEventRow: View {
    let action: GlideReport.Action
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(action.notice?.rawValue.capitalized ?? action.kind.rawValue.capitalized)
                    .font(.subheadline.weight(.medium))
                if let scroll = action.scroll { Text(scroll.rawValue).font(.caption) }
                Spacer()
                Text(String(format: "%.2f วิ", Double(action.atMs) / 1000)).monospacedDigit()
            }
            if action.notice == nil {
                Text("\(action.result.rawValue) · \(action.durationMs) ms")
                if let link = action.link { Text(link.label) }
                if let pickup = action.pickupMs, let service = action.serviceMs {
                    Text("Pickup \(pickup) ms · App service \(service) ms")
                }
                if let ms = action.screenMs { Text("อัปเดตหน้าจอใน \(ms) ms") }
                if action.timedOut == true { Text("หมดเวลารอหน้าจออัปเดต").foregroundStyle(.orange) }
                if let delay = action.queueMs, delay > 0 { Text("รอคิว \(delay) ms") }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
