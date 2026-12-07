import SwiftUI
import AppKit

/// Real vibrancy of whatever is behind the window (other apps, wallpaper).
/// This is what makes the floating panel read as glass rather than a grey card.
struct VibrancyView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.maskImage = Self.roundedMask(cornerRadius: DesignTokens.panelCorner)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }

    /// Stretchable 9-slice rounded-rect mask so the blur is clipped to the panel.
    static func roundedMask(cornerRadius: CGFloat) -> NSImage {
        let edge = cornerRadius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        image.resizingMode = .stretch
        return image
    }
}

/// Panel shell: vibrancy + specular highlight + hairline stroke + drop shadow.
struct GlassSurface<Content: View>: View {
    var corner: CGFloat = DesignTokens.panelCorner
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)

        ZStack {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                VibrancyView()
                // Specular sheen: brightest at the top edge, gone by mid panel.
                LinearGradient(
                    colors: [Color.white.opacity(0.10), Color.white.opacity(0.02), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }

            content()
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(Color.white.opacity(DesignTokens.hairlineOpacity), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.28), radius: 26, x: 0, y: 12)
    }
}

/// Deterministic glass capsule: translucent fill, hairline stroke, specular
/// top edge and a soft shadow. Used instead of `.glassEffect` so the chrome
/// renders identically everywhere (including offscreen snapshots).
struct GlassPillStyle: ViewModifier {
    var tint: Color?
    var isActive: Bool = false

    func body(content: Content) -> some View {
        content
            .font(DesignTokens.chipFont)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background {
                Capsule().fill(fill)
            }
            .overlay {
                Capsule().strokeBorder(Color.white.opacity(isActive ? 0.34 : 0.20), lineWidth: 0.5)
            }
            .overlay(alignment: .top) {
                // Specular highlight along the top edge of the capsule.
                Capsule()
                    .fill(LinearGradient(
                        colors: [Color.white.opacity(0.22), Color.clear],
                        startPoint: .top,
                        endPoint: .center
                    ))
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.16), radius: 5, x: 0, y: 2)
    }

    private var fill: Color {
        if isActive {
            return (tint ?? .accentColor).opacity(0.55)
        }
        return Color.white.opacity(0.10)
    }
}

extension View {
    func glassPill(tint: Color? = nil, isActive: Bool = false) -> some View {
        modifier(GlassPillStyle(tint: tint, isActive: isActive))
    }
}

struct GlassPill<Content: View>: View {
    var tint: Color?
    var isActive: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        content().glassPill(tint: tint, isActive: isActive)
    }
}