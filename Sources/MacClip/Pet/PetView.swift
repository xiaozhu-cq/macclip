import SwiftUI
import ClipCore

/// The desktop pet's content view: mascot + bubble + drag/click handling.
struct PetView: View {
    @Bindable var controller: PetController

    @State private var breathing = false
    @State private var dragSession = WindowDragSession()
    @State private var didDrag = false

    var body: some View {
        VStack(spacing: 0) {
            if let text = controller.bubbleText {
                PetBubble(text: text, width: controller.size.bodyWidth)
                    .padding(.bottom, 2)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            Spacer(minLength: 0)

            PetCharacter(
                bodyWidth: controller.size.bodyWidth,
                blink: controller.isBlinking,
                tilt: controller.tilt,
                squashY: breathing ? 1.035 : 1.0
            )
            .scaleEffect(controller.isHovering ? 1.06 : 1.0)
            .offset(y: -controller.hop)
            .animation(.easeOut(duration: 0.15), value: controller.isHovering)
            .contentShape(Rectangle())
            .onHover { controller.isHovering = $0 }
            .gesture(dragGesture)
            .contextMenu {
                Button("打开剪贴板面板") { controller.openPanel() }
                Button(ClipService.shared.isPaused ? "恢复记录" : "暂停记录") {
                    ClipService.shared.isPaused.toggle()
                }
                Button("设置…") { SettingsWindowController.shared.show() }
                Divider()
                Button("隐藏小宠物") { controller.hide() }
                Button("退出 MacClip") { NSApplication.shared.terminate(nil) }
            }
        }
        .frame(
            width: controller.size.windowSize.width,
            height: controller.size.windowSize.height,
            alignment: .bottom
        )
        .onAppear {
            guard !breathing else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
    }

    /// Distinguishes a click from a drag: under 3pt counts as a click and opens
    /// the panel. Movement is derived from absolute pointer positions, otherwise
    /// the window chases itself and jitters.
    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { _ in
                if !dragSession.isActive {
                    dragSession.begin(
                        origin: controller.windowOrigin,
                        clampFrame: controller.currentClampFrame()
                    )
                }
                guard let target = dragSession.targetOrigin() else { return }

                if dragSession.travel() > 3 { didDrag = true }
                guard didDrag else { return }
                controller.moveWindow(to: target, clampedInto: dragSession.clampFrame)
            }
            .onEnded { _ in
                if didDrag {
                    controller.persistPosition()
                } else {
                    controller.openPanel()
                }
                dragSession.end()
                didDrag = false
            }
    }
}
