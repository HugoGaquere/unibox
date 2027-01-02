import SwiftUI

/// The message that another one answers, in the message box.
struct QuoteView: View {
    let author: String
    let excerpt: String

    var body: some View {
        HStack(spacing: 9) {
            Capsule().fill(Theme.action).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(author).font(.footnote.weight(.semibold)).foregroundStyle(Theme.action)
                Text(excerpt).font(.footnote).foregroundStyle(Theme.label).lineLimit(1)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The message that another one answers, in a box of its own inside the bubble.
struct QuoteBox: View {
    let author: String
    let excerpt: String
    /// Whether the bubble is one of your own.
    let isBlue: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(author).font(.footnote.weight(.semibold)).foregroundStyle(isBlue ? Theme.onAction : Theme.quotedName)
            Text(excerpt).font(.footnote).foregroundStyle(isBlue ? Theme.onAction : Theme.label).lineLimit(2)
        }
        .padding(.vertical, 7)
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isBlue ? Theme.actionQuote : Theme.incomingQuote)
        .overlay(alignment: .leading) { Rectangle().fill(isBlue ? Theme.onAction : Theme.quotedName).frame(width: 4) }
        .clipShape(.rect(cornerRadius: 15))
    }
}

/// A quote above the text that answers it. The quote is as wide as the bubble, which is only as wide as it has to be.
struct QuotedLayout: Layout {
    private static let spacing: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let (quote, text) = measure(proposal, subviews) else { return .zero }
        return CGSize(width: quote.width, height: quote.height + Self.spacing + text.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let (quote, text) = measure(ProposedViewSize(width: bounds.width, height: nil), subviews) else { return }
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: quote.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + quote.height + Self.spacing), proposal: ProposedViewSize(text))
    }

    private func measure(_ proposal: ProposedViewSize, _ subviews: Subviews) -> (quote: CGSize, text: CGSize)? {
        guard subviews.count == 2 else { return nil }
        let limit = proposal.width ?? .infinity
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let width = min(max(text.width, subviews[0].sizeThatFits(.unspecified).width), limit)
        let quote = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return (CGSize(width: width, height: quote.height), text)
    }
}
