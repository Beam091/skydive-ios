import SwiftUI
import AVFoundation
import Accelerate

enum PhoneMic {
    static func activate(alternate: Bool = false) throws {
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.record, mode:.measurement)
        try? audio.setPreferredSampleRate(48000)
        try? audio.setPreferredIOBufferDuration(0.01)
        try audio.setActive(true)
        if let mic = audio.availableInputs?.first(where:{ $0.portType == .builtInMic }) {
            try audio.setPreferredInput(mic)
            if alternate, let front = mic.dataSources?.first(where:{ $0.orientation == .front && $0.dataSourceID != mic.selectedDataSource?.dataSourceID }) {
                try? mic.setPreferredDataSource(front)
            }
        }
    }
}

// A standalone check with no WebRTC, screen capture or file output.
struct MicrophoneCheck: View {
    @Environment(\.scenePhase) private var phase
    @State private var running = false
    @State private var muted = false
    @State private var result = "พูดสักสองสามคำระหว่างการทดสอบ 5 วินาที"
    @State private var peak: Float = 0
    var body: some View {
        VStack(spacing:24) {
            Image(systemName:running ? "waveform" : "mic").font(.system(size:52)).foregroundStyle(.blue)
            Text(result).font(.title3.weight(.medium)).multilineTextAlignment(.center)
            ProgressView(value:min(1,peak * 8)).accessibilityLabel("ระดับเสียงไมโครโฟนสูงสุด")
            Button(muted ? "เปิดไมค์และทดสอบ" : running ? "หยุดทดสอบ" : "ทดสอบไมโครโฟน") {
                if muted {
                    do { try AVAudioApplication.shared.setInputMuted(false); muted = false }
                    catch { result = "ไม่สามารถเปิดไมค์ได้"; return }
                }
                running.toggle()
            }.buttonStyle(.borderedProminent)
            Text("ทดสอบเฉพาะบน iPhone เครื่องนี้ ไม่บันทึกหรือส่งเสียงออกภายนอก")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(32).navigationTitle("ไมโครโฟน")
        .onChange(of:phase) { _, next in if next == .background { running = false } }
        .task(id:running) { if running { await check() } }
    }

    private func check() async {
        defer { running = false }
        peak = 0
        guard await AVAudioApplication.requestRecordPermission() else {
            result = "กรุณาอนุญาตการใช้ไมโครโฟนให้ Skydive ในแอปตั้งค่า"; return
        }
        guard !Task.isCancelled, phase == .active else { return }
        muted = AVAudioApplication.shared.isInputMuted
        guard !muted else { result = "ไมโครโฟนของ Skydive ถูกปิดเสียงอยู่"; return }
        let engine = AVAudioEngine()
        let session = AVAudioSession.sharedInstance()
        defer {
            engine.stop()
            try? session.setPreferredInput(nil)
            try? session.setActive(false,options:.notifyOthersOnDeactivation)
        }
        do {
            try PhoneMic.activate()
            let node = engine.inputNode
            let format = node.outputFormat(forBus:0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                result = "ไม่พบไมโครโฟน"; return
            }
            let (levels, sink) = AsyncStream<Float>.makeStream(bufferingPolicy:.bufferingNewest(1))
            node.installTap(onBus:0,bufferSize:2048,format:format,block:Self.meter(sink))
            defer { node.removeTap(onBus:0); sink.finish() }
            try engine.start()
            result = "พูดได้เลย…"
            let timeout = Task {
                try await Task.sleep(for:.seconds(5))
                sink.finish()
            }
            defer { timeout.cancel() }
            var received = false
            for await level in levels {
                received = true
                peak = max(peak,level)
            }
            if Task.isCancelled { result = "หยุดการทดสอบแล้ว" }
            else if !received { result = "ไมโครโฟนไม่เริ่มทำงาน" }
            else { result = peak > 3.0/32768 ? "ตรวจพบเสียงปกติ" : "ไม่ได้รับสัญญาณเสียงจากไมโครโฟน" }
        } catch { result = "ไม่สามารถเปิดไมค์ได้: \(error.localizedDescription)" }
    }

    nonisolated private static func meter(_ sink: AsyncStream<Float>.Continuation) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let samples = buffer.floatChannelData, buffer.frameLength > 0 else { return }
            var value: Float = 0
            vDSP_maxmgv(samples[0],1,&value,vDSP_Length(buffer.frameLength))
            sink.yield(value)
        }
    }
}
