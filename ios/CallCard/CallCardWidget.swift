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
                DynamicIslandExpandedRegion(.bottom) { HangUpButton(words: context.state.hangUp, wide: true) }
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
        HStack(spacing: 12) {
            PhoneMark(size: 44)
            CallWords(call: call)
            Spacer(minLength: 8)
            HangUpButton(words: call.hangUp)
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

struct HangUpButton: View {
    let words: String
    var wide = false

    var body: some View {
        Button(intent: HangUpIntent()) {
            Label { Text(verbatim: words) } icon: { Image(systemName: "phone.down.fill") }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 44)
                .background(Color.hangUp, in: Capsule())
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
