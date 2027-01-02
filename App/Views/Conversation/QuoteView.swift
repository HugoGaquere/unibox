import SwiftUI

/// The message that another one answers.
struct QuoteView: View {
    let author: String
    let excerpt: String
    let accent: Color
    let text: Color
    var lineLimit = 2

    var body: some View {
        HStack(spacing: 9) {
            Capsule().fill(accent).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(author).font(.footnote.weight(.semibold)).foregroundStyle(accent)
                Text(excerpt).font(.footnote).foregroundStyle(text).lineLimit(lineLimit)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
