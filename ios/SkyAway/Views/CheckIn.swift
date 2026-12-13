import SwiftUI

/// The M3 check-in card on the main screen (T085): the widget question, then the card question, each
/// with Yes and No of equal weight, and Skip to end the round. Thanks shows briefly after the last
/// answer. Only appears while `CheckIn.round` is set (test builds, day 7 or day 30).
struct CheckInCard: View {
    var checkIn: CheckIn

    var body: some View {
        if checkIn.round != nil {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: Copy.text("checkin.title"))
                    .font(.headline)
                    .foregroundStyle(Theme.inkSecondary)
                    .accessibilityAddTraits(.isHeader)
                switch checkIn.step {
                case .question(let question):
                    Text(verbatim: Copy.text(question == .widget ? "checkin.widget" : "checkin.card"))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("checkin.question.\(question.rawValue)")
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { answers; Spacer(minLength: 8); skip }
                        VStack(alignment: .leading, spacing: 8) { HStack(spacing: 12) { answers }; skip }
                    }
                    Text(verbatim: Copy.text("checkin.note"))
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                case .thanks:
                    Text(verbatim: Copy.text("checkin.thanks"))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .accessibilityIdentifier("checkin.thanks")
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.panelCorner, style: .continuous).fill(Theme.surface))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("checkin")
        }
    }

    @ViewBuilder private var answers: some View {
        answerButton(.yes, key: "checkin.yes")
        answerButton(.no, key: "checkin.no")
    }

    private func answerButton(_ answer: CheckIn.Answer, key: String) -> some View {
        Button { checkIn.answer(answer) } label: {
            Text(verbatim: Copy.text(key))
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 22)
                .padding(.vertical, 6)
                .frame(minWidth: 72, minHeight: 44)
                .overlay { Capsule().strokeBorder(Theme.accent, lineWidth: 1.5) }
                .contentShape(Capsule())
                .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("checkin.\(answer.rawValue)")
    }

    private var skip: some View {
        Button { checkIn.skip() } label: {
            Text(verbatim: Copy.text("checkin.skip"))
                .font(.body)
                .foregroundStyle(Theme.inkSecondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("checkin.skip")
    }
}
