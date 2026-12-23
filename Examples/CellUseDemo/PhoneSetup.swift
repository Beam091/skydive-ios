import DeviceHubMedia
import SwiftUI
import DeviceHubClient
import DeviceHubCore
import NetworkExtension
import UIKit

struct PhoneSetup: View {
    @Bindable var model: ProbeModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("glide.connectedOnce") private var returning = false
    @State private var stage: Stage = .welcome
    @State private var work: Task<Void,Never>?
    @State private var issue = ""
    @State private var openSettings = false
    @State private var retryPair = false
    @State private var tools = false

    enum Stage {
        case welcome, starting, pair, pairing, choose, finding, ready, failed
        var progress: Int {
            switch self {
            case .welcome, .starting: 1
            case .pair, .pairing: 2
            default: 3
            }
        }
    }

    private var busy: Bool { [.starting,.pairing,.finding].contains(stage) }
    private var title: String {
        switch stage {
        case .welcome: returning ? "เชื่อมต่อ iPhone อีกครั้ง" : "ให้สิทธิ์ Skydive ควบคุมเครื่อง"
        case .starting: "กำลังตั้งค่า Skydive"
        case .pair: "จับคู่ iPhone เครื่องนี้"
        case .pairing: model.pairingCode != nil ? "รหัสจับคู่ของคุณ" : "กำลังเตรียมรหัส…"
        case .choose: "เลือก iPhone เครื่องนี้"
        case .finding: "กำลังตรวจสอบ iPhone"
        case .ready: "พร้อมใช้งานแล้ว"
        case .failed: "ลองใหม่อีกครั้ง"
        }
    }
    private var detail: String {
        switch stage {
        case .welcome: return returning ? "Skydive จะใช้ข้อมูลจับคู่ที่บันทึกไว้ โปรดปลดล็อกเครื่องและเปิด Wi-Fi" : "Skydive ต้องเชื่อมต่อภายในเครื่องเพื่อดูหน้าจอและแตะแทนคุณ"
        case .starting: return "กดอนุญาตคำขอจาก iOS (อาจต้องกรอกรหัสผ่านเครื่อง)"
        case .pair: return "ขั้นตอนถัดไปจะต้องสลับไปแอปตั้งค่าของ iPhone โปรดอ่านวิธีก่อนเริ่ม"
        case .pairing:
            return model.pairingCode == nil ? "รออยู่หน้านี้จนกว่ารหัส 6 หลักจะปรากฏ" : "จำตัวเลข 6 หลักนี้ก่อนสลับไปแอปตั้งค่า และกรอกเฉพาะบนเครื่องนี้เท่านั้น"
        case .choose: return "เลือกเฉพาะ iPhone เครื่องที่คุณถืออยู่"
        case .finding: return "เปิด Wi-Fi ค้างไว้และถือเครื่องในแนวตั้ง กำลังตรวจสอบหน้าจอและการควบคุมสัมผัส"
        case .ready: return "เชื่อมต่อ iPhone สำเร็จแล้ว พร้อมเริ่มเซสชันได้ทันที"
        case .failed: return issue
        }
    }
    private var symbol: String {
        switch stage {
        case .welcome, .starting: "lock.shield.fill"
        case .pair, .pairing: "gearshape.fill"
        case .ready: "checkmark"
        case .failed: "arrow.clockwise"
        default: "iphone"
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing:20) {
                if stage != .ready && stage != .failed && !returning {
                    HStack(spacing:6) {
                        ForEach(1...3,id:\.self) { i in
                            Capsule().fill(i <= stage.progress ? Color.blue : Color.blue.opacity(0.14)).frame(height:5)
                        }
                    }.frame(width:116).accessibilityLabel("ขั้นตอนที่ \(stage.progress) จาก 3")
                }
                Image(systemName:symbol).font(.system(size:36,weight:.medium))
                    .foregroundStyle(.white).frame(width:86,height:86)
                    .background(LinearGradient(colors:[.cyan,.blue,.indigo],startPoint:.topLeading,endPoint:.bottomTrailing),in:Circle())
                    .shadow(color:.blue.opacity(0.2),radius:14,y:7).accessibilityHidden(true)
                VStack(spacing:10) {
                    Text(title).font(.title.bold()).tracking(-0.6).accessibilityAddTraits(.isHeader)
                    Text(detail).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.multilineTextAlignment(.center)
                if busy && !(stage == .pairing && model.pairingCode != nil) { ProgressView().accessibilityLabel(title) }
                instructions
            }.padding(.horizontal,24).padding(.vertical,20).frame(maxWidth:.infinity)
        }
        .background(LinearGradient(colors:[Color(red:0.9,green:0.95,blue:1),.white],startPoint:.top,endPoint:.bottom).ignoresSafeArea())
        .safeAreaInset(edge:.bottom) {
            if !busy && stage != .choose {
                VStack(spacing:12) { buttons }.frame(maxWidth:.infinity)
                    .padding(.horizontal,24).padding(.vertical,12)
            }
        }
        .navigationTitle("ตั้งค่าควบคุมโทรศัพท์").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement:.cancellationAction) {
                Button(busy || stage == .choose ? "ยกเลิก" : "ปิด") {
                    if busy || stage == .choose { disconnect() }
                    dismiss()
                }
            }
            if !busy && (model.hasSession || !model.devices.isEmpty || model.localConnection.status == .connected) {
                ToolbarItem(placement:.primaryAction) {
                    Menu {
                        if model.hasSession || model.agentRun != nil {
                            Button("เครื่องมือควบคุมอื่น",systemImage:"slider.horizontal.3") { tools = true }
                        }
                        if model.hasSession || model.localConnection.status == .connected {
                            Button("ตัดการเชื่อมต่อ",systemImage:"power",role:.destructive) { disconnect() }
                        }
                        if !model.devices.isEmpty {
                            Button("จับคู่ใหม่อีกครั้ง",systemImage:"arrow.clockwise") { begin(forcePair:true) }
                        }
                    } label: { Image(systemName:"ellipsis.circle") }.accessibilityLabel("ตัวเลือกเพิ่มเติม")
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .onAppear {
            if model.phoneReady { stage = .ready }
            else if model.localConnection.status == .connected && model.initialized && !model.hasSession {
                if model.devices.isEmpty { stage = .pair }
                else if model.devices.count > 1 || (UserDefaults.standard.string(forKey:"glide.lastPhone").map { saved in
                    !model.devices.contains { $0.id.rawValue == saved }
                } ?? false) { stage = .choose }
            }
            else if model.agentRun != nil { tools = true }
        }
        .onChange(of:model.phoneReady) { _, ready in
            if stage == .ready && !ready && !tools { stage = .welcome }
        }
        .sheet(isPresented:$tools,onDismiss:{ stage = model.phoneReady ? .ready : .welcome }) {
            NavigationStack {
                ScrollView { GlidePanel(model:model).padding() }
                    .navigationTitle("เครื่องมือควบคุมอื่น").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("เสร็จสิ้น") { tools = false } }
            }
        }
    }

    @ViewBuilder private var instructions: some View {
        switch stage {
        case .welcome, .starting:
            VStack(spacing:18) {
                item("network","เครือข่ายภายในเครื่อง (Local Network)","แตะอนุญาตเพื่อให้ Skydive ค้นหา iPhone เครื่องนี้ได้")
                item("shield","การตั้งค่า Local VPN","แตะอนุญาตเพื่อเชื่อม Skydive กับเครื่องนี้ (อาจตัดการเชื่อมต่อ VPN อื่นชั่วคราว)")
            }.card()
        case .pair, .pairing:
            if let code = model.pairingCode, stage == .pairing {
                Text(code).font(.system(size:40,weight:.bold,design:.monospaced))
                    .tracking(4).minimumScaleFactor(0.65).lineLimit(1)
                    .foregroundStyle(.blue).privacySensitive().card()
            }
            VStack(spacing:18) {
                item("1.circle.fill","เปิดแอปตั้งค่า","ไปที่ ความเป็นส่วนตัวและความปลอดภัย → โหมดนักพัฒนา (Developer Mode)")
                item("2.circle.fill","แตะจับคู่กับ Skydive","กรอกรหัสผ่านเครื่องหากระบบถาม")
                item("3.circle.fill","กรอกรหัส 6 หลัก","กลับมาที่ Skydive หลังจับคู่เสร็จ หากลืมรหัสสามารถสลับกลับมาดูได้")
            }.card()
            if stage == .pairing && model.pairingCode != nil {
                Button("เริ่มจับคู่ใหม่") {
                    work?.cancel()
                    stage = .starting
                    work = Task {
                        await model.stop()
                        guard !Task.isCancelled else { return }
                        pair()
                    }
                }.buttonStyle(.bordered)
            }
        case .choose:
            ForEach(model.devices) { device in
                Button(device.name) { work = Task { await find(device) } }.buttonStyle(.bordered)
            }
        case .ready:
            VStack(spacing:16) {
                item("checkmark.circle.fill","เชื่อมต่อหน้าจอแล้ว","Skydive สามารถอ่านหน้าจอเครื่องนี้ได้")
                item("hand.tap.fill","ระบบสัมผัสพร้อมใช้งาน","กลับมาที่ Skydive หรือกดหยุดบน Dynamic Island ได้ตลอดเวลา")
            }.card()
        default: EmptyView()
        }
    }

    private func item(_ icon:String,_ name:String,_ body:String) -> some View {
        HStack(alignment:.top,spacing:12) {
            Image(systemName:icon).font(.title3).foregroundStyle(.blue).frame(width:26)
            VStack(alignment:.leading,spacing:4) {
                Text(name).font(.headline)
                Text(body).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    @ViewBuilder private var buttons: some View {
        switch stage {
        case .welcome: primary(returning ? "เชื่อมต่อใหม่" : "ดำเนินการต่อ") { begin() }
        case .pair: primary("เริ่มจับคู่") { pair() }
        case .ready: primary("เสร็จสิ้น") { dismiss() }
        case .failed:
            if openSettings { Button("เปิดการตั้งค่า Skydive") { UIApplication.shared.open(URL(string:UIApplication.openSettingsURLString)!) } }
            primary(retryPair ? "จับคู่ใหม่" : "ลองอีกครั้ง") { begin(forcePair:retryPair) }
        default: EmptyView()
        }
    }

    private func primary(_ text:String, action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Text(text).font(.headline).frame(maxWidth:.infinity,minHeight:56)
                .foregroundStyle(.white).background(Color(red:0.14,green:0.35,blue:0.88),in:RoundedRectangle(cornerRadius:20))
        }.disabled(model.closing)
    }

    private func disconnect() {
        work?.cancel()
        model.localConnection.disconnect()
        stage = .welcome
        work = Task { await model.stop() }
    }

    private func begin(forcePair:Bool = false) {
        stage = .starting
        openSettings = false
        retryPair = false
        work = Task {
            if model.hasSession || model.agentRun != nil || model.initialized { await model.stop() }
            guard !Task.isCancelled else { return }
            do { try await model.localConnection.connect(displayName:"Skydive") }
            catch {
                if !Task.isCancelled { fail("กรุณาอนุญาตให้ Skydive เพิ่มการตั้งค่า VPN และปิด VPN อื่นชั่วคราว") }
                return
            }
            guard !Task.isCancelled else { return }
            await model.prepare()
            guard !Task.isCancelled else { return }
            guard model.initialized else { fail("กรุณาเปิด Wi-Fi และอนุญาต Local Network ในตั้งค่าของ Skydive",settings:true); return }
            model.startDiscovery()
            if forcePair || model.devices.isEmpty { stage = .pair }
            else if model.devices.count == 1 { await find(model.devices[0]) }
            else { stage = .choose }
        }
    }

    private func pair() {
        stage = .pairing
        guard model.canStart else { fail("กรุณารอสักครู่แล้วลองใหม่อีกครั้ง",pair:true); return }
        model.startPairing()
        work = Task {
            let start = Date()
            while model.pairing {
                let limit: TimeInterval = model.pairingCode == nil ? 20 : 120
                if Date().timeIntervalSince(start) > limit && !model.pairedNow {
                    await model.stop()
                    guard !Task.isCancelled else { return }
                    fail("หมดเวลาจับคู่ กรุณาเปิด Wi-Fi แล้วเริ่มใหม่เพื่อรับรหัสชุดใหม่",pair:true)
                    return
                }
                do { try await Task.sleep(for:.milliseconds(250)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            guard model.pairedNow, let selected = model.justPairedDevice else {
                explain("การจับคู่ยังไม่สำเร็จ กรุณาเริ่มใหม่และกรอกรหัสใน Developer Mode",pair:true)
                return
            }
            await find(selected)
        }
    }

    private func find(_ selected: DeviceSummary) async {
        stage = .finding
        while model.backgrounded {
            do { try await Task.sleep(for:.milliseconds(200)) } catch { return }
        }
        do {
            try await model.waitForPhone(selected)
            returning = true
            stage = .ready
            return
        } catch {
            guard !Task.isCancelled else { return }
        }
        if model.hasSession || model.connecting { await model.stop() }
        guard !Task.isCancelled else { return }
        explain("ไม่พบ iPhone เครื่องนี้ กรุณาเปิด Wi-Fi ปลดล็อกเครื่อง และตรวจสอบสิทธิ์ Local Network",settings:true)
    }

    private func fail(_ text:String,settings:Bool = false,pair:Bool = false) {
        issue = text; openSettings = settings; retryPair = pair; stage = .failed
    }

    private func explain(_ fallback:String,settings:Bool = false,pair:Bool = false) {
        switch model.lastFailure {
        case .localNetworkDenied: fail("กรุณาเปิดสิทธิ์ Local Network ให้ Skydive แล้วลองใหม่",settings:true)
        case .developerModeDisabled: fail("เปิด ตั้งค่า → ความเป็นส่วนตัวและความปลอดภัย → Developer Mode แล้วรีสตาร์ทเครื่อง")
        case .deviceLocked: fail("กรุณาปลดล็อก iPhone แล้วลองใหม่")
        case .deviceBusy: fail("กรุณาหยุดเซสชันควบคุมโทรศัพท์อื่นก่อนแล้วลองใหม่")
        case .developerImageUnavailable,.developerImageIncompatible:
            fail("เชื่อมต่อ iPhone กับ Xcode บน Mac หนึ่งครั้งเพื่อเตรียมพร้อมสำหรับการควบคุม")
        case .needsPairing,.pairingTimedOut,.pairingRejected,.incorrectPairingCode,.corruptPairingRecord,.peerAuthenticationFailed:
            fail("เริ่มจับคู่ใหม่อีกครั้ง เลือก Skydive ใน Developer Mode แล้วกรอกรหัสล่าสุด",pair:true)
        case .decoderFailed,.mediaStalled: fail("ถือ iPhone ในแนวตั้ง ปลดล็อกเครื่อง แล้วลองใหม่อีกครั้ง")
        default: fail(fallback,settings:settings,pair:pair)
        }
    }
}

private extension View {
    func card() -> some View {
        padding(20).frame(maxWidth:.infinity).background(.white,in:RoundedRectangle(cornerRadius:24))
            .shadow(color:.blue.opacity(0.07),radius:16,y:6)
    }
}
