import SwiftUI

/// The MacClip mascot: a soft-edged blue blob with dash eyes.
///
/// The "blurred edge" comes from a dedicated halo layer — blurring the solid body
/// itself just makes the whole character look out of focus.
struct PetCharacter: View {
    var bodyWidth: CGFloat
    var blink: Bool = false
    var tilt: Double = 0
    var squashY: CGFloat = 1

    private var bodyHeight: CGFloat { bodyWidth * 1.1 }
    private var cornerRadius: CGFloat { bodyHeight * 0.40 }

    private var glowColor: Color {
        Color(red: 0.30, green: 0.47, blue: 1.00)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    private var gradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.42, green: 0.62, blue: 1.00),
                Color(red: 0.24, green: 0.39, blue: 0.95),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        ZStack {
            // Solid body. Two shadow passes give a Gaussian falloff (a natural
            // soft edge) — stacked blurred copies would band into visible rings.
            shape
                .fill(gradient)
                .frame(width: bodyWidth, height: bodyHeight)
                .shadow(color: glowColor.opacity(0.55), radius: bodyWidth * 0.07)
                .shadow(color: glowColor.opacity(0.30), radius: bodyWidth * 0.20)

            // Bottom shading for volume.
            shape
                .fill(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.10)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                )
                .frame(width: bodyWidth, height: bodyHeight)

            // Soft top highlight.
            Ellipse()
                .fill(Color.white.opacity(0.09))
                .frame(width: bodyWidth * 0.40, height: bodyHeight * 0.13)
                .blur(radius: bodyWidth * 0.14)
                .offset(y: -bodyHeight * 0.28)

            // Inner rim light: subtle, heavily blurred, otherwise it reads as an
            // outline ring instead of a glassy edge.
            shape
                .strokeBorder(Color.white.opacity(0.16), lineWidth: max(0.8, bodyWidth * 0.008))
                .frame(width: bodyWidth - 1, height: bodyHeight - 1)
                .blur(radius: bodyWidth * 0.032)

            // Dash eyes — deliberately crisp, matching the reference look.
            HStack(spacing: bodyWidth * 0.20) {
                Capsule()
                    .fill(Color.white.opacity(0.96))
                    .frame(width: bodyWidth * 0.15, height: blink ? bodyWidth * 0.022 : bodyWidth * 0.034)
                Capsule()
                    .fill(Color.white.opacity(0.96))
                    .frame(width: bodyWidth * 0.15, height: blink ? bodyWidth * 0.022 : bodyWidth * 0.034)
            }
            .offset(y: -bodyHeight * 0.02)
        }
        .frame(width: bodyWidth * 1.5, height: bodyHeight * 1.4)
        .scaleEffect(x: 1 + (1 - squashY) * 0.5, y: squashY, anchor: .bottom)
        .rotationEffect(.degrees(tilt), anchor: .bottom)
    }
}

/// White speech card with a small tail, sitting above the pet.
struct PetBubble: View {
    var text: String
    var width: CGFloat

    var body: some View {
        VStack(spacing: -2) {
            Text(text)
                .font(.system(size: max(9, width * 0.11), weight: .medium))
                .padding(.horizontal, width * 0.095)
                .padding(.vertical, width * 0.057)
                .background(
                    RoundedRectangle(cornerRadius: width * 0.10, style: .continuous)
                        .fill(Color.white.opacity(0.96))
                        .shadow(color: .black.opacity(0.10), radius: 5, y: 1.5)
                )
                .foregroundStyle(Color(red: 0.13, green: 0.15, blue: 0.23))
                .fixedSize()

            BubbleTail()
                .fill(Color.white.opacity(0.96))
                .frame(width: width * 0.09, height: width * 0.05)
        }
    }
}

private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}