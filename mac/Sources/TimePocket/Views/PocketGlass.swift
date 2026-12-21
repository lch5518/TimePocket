import SwiftUI

// Keep the controls in the system's material layer. The popover, sidebar,
// sheets and lists supply their own backgrounds.
extension View {
    func pocketAction(prominent: Bool = false) -> some View {
        modifier(PocketActionStyle(prominent: prominent))
    }

    // Floating utility panels can dim the standard button style even when
    // their timer actions are available. Keep the label at primary contrast.
    @ViewBuilder
    func panelAction(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            buttonStyle(PanelButtonStyle(prominent: prominent))
        } else {
            pocketAction(prominent: prominent)
        }
        #else
        pocketAction(prominent: prominent)
        #endif
    }

    @ViewBuilder
    func pocketActionGroup() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 4) { self }
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// One shared surface for a compact group of borderless navigation buttons.
    func pocketNavigation() -> some View {
        self.buttonStyle(.borderless)
            .foregroundStyle(.primary)
            .padding(.horizontal, 4)
            .modifier(NavigationSurface())
    }
}

private struct PocketActionStyle: ViewModifier {
    let prominent: Bool

    @ViewBuilder func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            if prominent {
                content.buttonStyle(.glassProminent).tint(.orange)
            } else {
                content.buttonStyle(.glass).foregroundStyle(.primary)
            }
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    @ViewBuilder private func fallback(_ content: Content) -> some View {
        if prominent {
            content.buttonStyle(.borderedProminent).tint(.orange)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

private struct NavigationSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content.background(Color(nsColor: .controlBackgroundColor), in: Capsule())
                .overlay { Capsule().strokeBorder(.secondary, lineWidth: 1).allowsHitTesting(false) }
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                content.glassEffect(.regular, in: Capsule())
            } else {
                content.background(.regularMaterial, in: Capsule())
            }
            #else
            content.background(.regularMaterial, in: Capsule())
            #endif
        }
    }
}

#if compiler(>=6.2)
@available(macOS 26, *)
private struct PanelButtonStyle: ButtonStyle {
    let prominent: Bool
    @Environment(\.controlSize) private var size
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 10)
            .frame(minHeight: size == .large ? 34 : 28)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.65 : 1)
        if reduceTransparency || contrast == .increased {
            label.background(Color(nsColor: .controlBackgroundColor), in: Capsule())
                .overlay { Capsule().strokeBorder(prominent ? Color.orange : Color.secondary, lineWidth: 1.5) }
        } else {
            label.glassEffect(.regular.tint(prominent ? .orange.opacity(0.40) : nil).interactive(), in: Capsule())
        }
    }
}
#endif
