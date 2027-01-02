import SwiftUI

/// One chip for each network, and All. A menu at very large text sizes.
struct NetworkFilter: View {
    let networks: [Network]
    @Binding var selection: Network?
    var inset: CGFloat = 20
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if networks.count > 1 {
            if typeSize.isAccessibilitySize {
                Menu {
                    Picker("Network", selection: $selection) {
                        Text("All networks").tag(Network?.none)
                        ForEach(networks) { Text($0.title).tag(Network?.some($0)) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(selection?.title ?? "All networks")
                        Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                    }
                    .foregroundStyle(Theme.label)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(.capsule)
                    .glass(in: Capsule(), isInteractive: true)
                }
                .buttonStyle(.plain)
                .tint(Theme.label)
                .padding(.horizontal, inset)
                .padding(.vertical, 4)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        chip("All", value: nil)
                        ForEach(networks) { chip($0.title, value: $0) }
                    }
                    .padding(.horizontal, inset)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func chip(_ title: String, value: Network?) -> some View {
        let isSelected = selection == value
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { selection = value }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .foregroundStyle(isSelected ? Theme.canvas : Theme.label)
                .background(isSelected ? Theme.label : Theme.incoming, in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
