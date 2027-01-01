import SwiftUI

/// Liquid Glass on iOS 26 and later, the system material before. See design/GLASS.md.
private struct GlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    let isInteractive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(Glass.regular.tint(tint).interactive(isInteractive), in: shape)
        } else if let tint {
            content.background(tint, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}

extension View {
    func glass(in shape: some Shape, tint: Color? = nil, isInteractive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, isInteractive: isInteractive))
    }

    /// The one main action of a form or an empty screen.
    func primaryAction() -> some View {
        buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large).tint(Theme.action)
    }
}

/// The label of a main action that fills the width.
struct PrimaryLabel: View {
    let title: String
    var isBusy = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Group {
            if isBusy { ProgressView() } else { Text(title).bold() }
        }
        .frame(maxWidth: .infinity, minHeight: 32)
        .foregroundStyle(isEnabled ? Theme.onAction : Theme.secondary)
    }
}

/// Glass shapes that sit close together without joining.
struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: 4) { content }
        } else {
            content
        }
    }
}

/// A round control that floats above content. Use it as the label of a plain button or menu.
struct Glyph: View {
    let symbol: String
    var color = Theme.label
    /// Filled with the action colour, for the one main action of a group.
    var isProminent = false
    var isBusy = false
    var size: CGFloat = 48
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Group {
            if isBusy {
                ProgressView()
            } else {
                Image(systemName: symbol).font(.system(size: size * 0.42, weight: isProminent ? .semibold : .regular))
            }
        }
        .foregroundStyle(isProminent ? Theme.onAction : color)
        .opacity(isEnabled || isProminent ? 1 : 0.4)
        .frame(width: size, height: size)
        .contentShape(.circle)
        .glass(in: Circle(), tint: isProminent ? Theme.action.opacity(isEnabled ? 1 : 0.5) : nil, isInteractive: true)
    }
}

/// Pins a bar to the top or bottom edge. Content scrolls behind it.
struct EdgeBar<Bar: View>: ViewModifier {
    let edge: VerticalEdge
    /// Only used before iOS 26, which blends bars into the content instead.
    var background = Color.clear
    @ViewBuilder let bar: Bar

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.safeAreaBar(edge: edge, spacing: 0) { bar }
        } else {
            content.safeAreaInset(edge: edge, spacing: 0) { bar.frame(maxWidth: .infinity).background(background) }
        }
    }
}
