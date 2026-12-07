import SwiftUI
import AppKit
import ClipCore

/// The floating clipboard panel.
struct PanelView: View {
    @Bindable private var service = ClipService.shared
    @Bindable private var model = PanelModel.shared
    @Bindable private var coordinator = PasteCoordinator.shared

    @FocusState private var searchFocused: Bool
    @State private var hoveredID: Int64?
    @State private var dragStartOrigin: CGPoint?
    @State private var isHandleHovered = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private var items: [ClipItem] { model.filtered(service.items) }

    var body: some View {
        GlassSurface {
            VStack(spacing: 0) {
                dragBar
                header
                divider
                content
                divider
                footer
            }
        }
        .frame(width: DesignTokens.panelWidth, height: DesignTokens.panelHeight)
        .overlay(alignment: .top) {
            if let toast {
                toastBanner(toast)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            searchFocused = true
            model.sync(with: items)
        }
        .onChange(of: items.count) { _, _ in
            model.sync(with: items)
        }
        .onChange(of: service.lastRejection) { _, newValue in
            guard let newValue else { return }
            showToast(newValue)
        }
        .onChange(of: service.errorMessage) { _, newValue in
            guard let newValue else { return }
            showToast(newValue)
        }
        .onExitCommand {
            PanelController.shared.hide()
        }
    }

    // MARK: - Drag bar

    /// Thin strip at the very top: drag it to move the panel. The position is
    /// remembered, so the next open reuses it instead of re-centring.
    private var dragBar: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(Color.white.opacity(isHandleHovered ? 0.34 : 0.16))
                .frame(width: 40, height: 3)
        }
        .frame(maxWidth: .infinity)
        .frame(height: DesignTokens.dragBarHeight)
        .contentShape(Rectangle())
        .onHover { isHandleHovered = $0 }
        .gesture(panelDragGesture)
        .help("拖动这里移动面板")
    }

    private var panelDragGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if dragStartOrigin == nil {
                    dragStartOrigin = PanelController.shared.panelOrigin
                }
                guard let start = dragStartOrigin else { return }
                PanelController.shared.movePanel(
                    to: CGPoint(
                        x: start.x + value.translation.width,
                        y: start.y - value.translation.height
                    )
                )
            }
            .onEnded { _ in
                dragStartOrigin = nil
                PanelController.shared.persistPanelOrigin()
            }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField("搜索历史", text: $service.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($searchFocused)

                if !service.searchText.isEmpty {
                    Button {
                        service.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))

            HStack(spacing: 6) {
                filterChip(nil, "全部")
                filterChip(.text, "文本")
                filterChip(.image, "图片")
                filterChip(.files, "文件")

                Spacer(minLength: 0)

                if service.isPaused {
                    GlassPill(tint: .orange) {
                        Text("已暂停").foregroundStyle(.orange)
                    }
                }

                Button {
                    PanelController.shared.hide()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .help("关闭面板（Esc）")
            }
        }
        .padding(.horizontal, DesignTokens.hPadding)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private func filterChip(_ kind: ClipKind?, _ title: String) -> some View {
        let isActive = model.kindFilter == kind
        Button {
            model.kindFilter = kind
            // Keep the selection on a row that is actually visible.
            model.sync(with: model.filtered(service.items))
        } label: {
            Text(title)
                .foregroundStyle(isActive ? Color.white : Color.secondary)
                .glassPill(isActive: isActive)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        ZStack {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { item in
                            ClipRowView(
                                item: item,
                                isSelected: item.id == model.selectedID,
                                isHovered: hoveredID == item.id
                            )
                            .id(item.id)
                            .onHover { hovering in
                                hoveredID = hovering ? item.id : nil
                            }
                            .onTapGesture {
                                model.select(item)
                                PasteCoordinator.shared.paste(item)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.never)
                .onChange(of: model.selectedID) { _, newValue in
                    guard let newValue else { return }
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
                .onChange(of: items.count) { _, _ in
                    model.sync(with: items)
                }
                .onAppear {
                    model.sync(with: items)
                    if let id = model.selectedID {
                        proxy.scrollTo(id, anchor: .top)
                    }
                }
            }
            .onHover { hovering in
                if !hovering { hoveredID = nil }
            }
            .opacity(items.isEmpty ? 0 : 1)

            if items.isEmpty {
                emptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: service.searchText.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
            Text(service.searchText.isEmpty ? "暂无记录" : "没有匹配的记录")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            if service.searchText.isEmpty {
                Text("复制文本、图片或文件后会自动记录")
                    .font(DesignTokens.hintFont)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                if !coordinator.isAutoPasteAvailable {
                    coordinator.requestAccessibility()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: coordinator.isAutoPasteAvailable
                          ? "checkmark.shield.fill"
                          : "exclamationmark.shield.fill")
                    Text(coordinator.isAutoPasteAvailable ? "自动粘贴已开启" : "开启自动粘贴")
                }
                .font(DesignTokens.hintFont)
                .foregroundStyle(coordinator.isAutoPasteAvailable ? Color.secondary : Color.orange)
            }
            .buttonStyle(.plain)
            .help(coordinator.isAutoPasteAvailable
                  ? "回车会把内容直接粘贴到上一个应用"
                  : "授予辅助功能权限后，回车可直接粘贴到上一个应用")

            Spacer(minLength: 0)

            Text("\(items.count) 条")
                .font(DesignTokens.hintFont)
                .foregroundStyle(.tertiary)

            Text("↵ 粘贴 · ⌘↵ 复制 · ⌘P 置顶")
                .font(DesignTokens.hintFont)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, DesignTokens.hPadding)
        .padding(.vertical, 9)
    }

    // MARK: - Chrome

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(DesignTokens.separatorOpacity))
            .frame(height: 0.5)
    }

    private func toastBanner(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 10))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassPill()
        .padding(.horizontal, 20)
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}