import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private struct Badge: View {
    let size: CGFloat
    var turns = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            SkydiveEmblem(size: size, compact: true)
                .rotationEffect(.degrees(reduceMotion ? 0 : Double(turns) * 36))
                .animation(reduceMotion ? nil : .smooth(duration: 0.46), value: turns)
            SkydiveEmblem(size: size, compact: true)
                .mask {
                    RadialGradient(
                        colors: [.black, .clear],
                        center: .center,
                        startRadius: size * 0.29,
                        endRadius: size * 0.36
                    )
                }
                .accessibilityHidden(true)
        }
    }
}

private struct IslandActionButtons: View {
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 8 : 10) {
            Button(intent: CommandSkydiveIntent()) {
                Label("สั่งงาน", systemImage: "text.bubble.fill")
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: compact ? 30 : 34)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)

            Button(intent: StopSkydiveIntent()) {
                Label("หยุด", systemImage: "stop.fill")
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    .frame(minWidth: compact ? 64 : 76, minHeight: compact ? 30 : 34)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
    }
}

@main struct SkydiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SkydiveAttributes.self) { context in
            let showDone = context.state.isVisionAgent && context.state.feedbackNote?.kind == .done
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Badge(size: 46, turns: context.state.turns)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("Skydive").font(.headline)
                            if let note = context.state.feedbackNote, note.needsAlert || showDone {
                                Text(context.state.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if let issue = context.state.issue {
                            Text(issue.title).font(.subheadline).foregroundStyle(.secondary)
                        } else if let note = context.state.feedbackNote, note.needsAlert || showDone {
                            Text(verbatim: note.text)
                                .font(.subheadline)
                                .lineLimit(3)
                                .privacySensitive()
                        } else if context.state.isVisionAgent {
                            Text(context.state.sharingActive ? context.state.title : "หยุดชั่วคราว")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(context.state.sharingActive ? "กำลังแชร์หน้าจอและไมโครโฟน" : context.state.title)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                IslandActionButtons()
            }
            .padding(16)
        } dynamicIsland: { context in
            let showDone = context.state.isVisionAgent && context.state.feedbackNote?.kind == .done
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Badge(size: 40, turns: context.state.turns)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 3) {
                        Text("Skydive").font(.headline)
                        Text(context.state.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let issue = context.state.issue {
                            Text(issue.hint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if case .feedback(let note) = context.state.phase {
                            Text(verbatim: note.text)
                                .font(.subheadline)
                                .lineLimit(4)
                                .privacySensitive()
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        IslandActionButtons(compact: true)
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
                }
            } compactLeading: {
                Badge(size: 22, turns: context.state.turns)
            } compactTrailing: {
                if context.state.issue != nil {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                        .accessibilityLabel(context.state.title)
                } else if let note = context.state.feedbackNote, note.needsAlert || showDone {
                    HStack(spacing: 3) {
                        if note.kind == .done {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.green)
                        } else if note.kind == .help {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.orange)
                        }
                        Text(verbatim: note.islandText)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .privacySensitive()
                    }
                    .accessibilityLabel(note.text)
                } else if context.state.isVisionAgent && context.state.sharingActive {
                    Image(systemName: context.state.feedbackNote?.kind == .progress ? "sparkles" : "text.bubble.fill")
                        .font(.caption2)
                        .foregroundStyle(.cyan)
                        .accessibilityLabel(context.state.title)
                } else if context.state.sharingActive {
                    VoiceBars(levels: context.state.levels)
                } else if context.state.phase == .ready {
                    Image(systemName: "ellipsis")
                } else {
                    Image(systemName: "pause.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } minimal: {
                if let note = context.state.feedbackNote, note.needsAlert || showDone {
                    let symbol = note.kind == .done ? "checkmark.circle.fill"
                        : (note.kind == .help ? "exclamationmark.circle.fill" : "bubble.left.fill")
                    let tint: Color = note.kind == .done ? .green
                        : (note.kind == .help ? .orange : .cyan)
                    Image(systemName: symbol)
                        .font(.caption2)
                        .foregroundStyle(tint)
                        .accessibilityLabel(note.text)
                } else {
                    Badge(size: 22, turns: context.state.turns)
                }
            }
        }
    }
}

private struct VoiceBars: View {
    let levels: [Int]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 2) {
            ForEach(levels.indices, id: \.self) { i in
                let taper = 1 - CGFloat(abs(i - 2)) * 0.16
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.72, green: 0.98, blue: 1), .cyan, .blue],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 3, height: 3 + CGFloat(levels[i]) * 2 * taper)
            }
        }
        .frame(width: 27, height: 20)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: levels)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ระดับเสียงไมโครโฟน")
        .accessibilityValue("\(levels.max() ?? 0) จาก 8")
    }
}
