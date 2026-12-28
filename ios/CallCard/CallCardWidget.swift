import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct CallCardBundle: WidgetBundle {
    var body: some Widget {
        CallCardWidget()
    }
}

struct CallCardWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CallCard.self) { context in
            CallBanner(call: context.state)
                .activityBackgroundTint(.felt)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { PhoneMark(size: 40) }
                DynamicIslandExpandedRegion(.center) { CallWords(call: context.state) }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.question { Answers(call: context.state) } else { HangUpButton(words: context.state.hangUp, wide: true) }
                }
            } compactLeading: {
                Image(systemName: "phone.fill").foregroundStyle(.green)
            } compactTrailing: {
                Text(verbatim: "Joffre").font(.caption.weight(.semibold))
            } minimal: {
                Image(systemName: "phone.fill").foregroundStyle(.green)
            }
            .keylineTint(.green)
        }
    }
}

struct CallBanner: View {
    let call: CallCard.ContentState

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                PhoneMark(size: 44)
                CallWords(call: call)
                Spacer(minLength: 8)
                if !call.question { HangUpButton(words: call.hangUp) }
            }
            if call.question { Answers(call: call) }
        }
        .padding(16)
    }
}

struct CallWords: View {
    let call: CallCard.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: call.title).font(.headline).lineLimit(2)
            Text(verbatim: call.body).font(.subheadline).opacity(0.85).lineLimit(2)
        }
        .foregroundStyle(.white)
        .minimumScaleFactor(0.8)
    }
}

struct PhoneMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "phone.fill")
            .font(.system(size: size * 0.45))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color.call, in: Circle())
            .accessibilityHidden(true)
    }
}

struct Answers: View {
    let call: CallCard.ContentState

    var body: some View {
        HStack(spacing: 10) {
            CallButton(words: call.stay, icon: "phone.fill", color: .call, wide: true, intent: StayIntent())
            HangUpButton(words: call.hangUp, wide: true)
        }
    }
}

struct HangUpButton: View {
    let words: String
    var wide = false

    var body: some View {
        CallButton(words: words, icon: "phone.down.fill", color: .hangUp, wide: wide, intent: HangUpIntent())
    }
}

struct CallButton<Intent: AppIntent>: View {
    let words: String
    let icon: String
    let color: Color
    let wide: Bool
    let intent: Intent

    var body: some View {
        Button(intent: intent) {
            Label { Text(verbatim: words) } icon: { Image(systemName: icon) }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 14)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 44)
                .background(color, in: Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: !wide, vertical: false)
    }
}

extension Color {
    static let felt = Color(red: 0.114, green: 0.42, blue: 0.439)
    static let call = Color(red: 0.12, green: 0.52, blue: 0.27)
    static let hangUp = Color(red: 0.75, green: 0.16, blue: 0.14)
}
