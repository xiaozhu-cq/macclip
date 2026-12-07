import SwiftUI
import AppKit
import ClipCore

/// One history row: kind badge (or image thumbnail), preview, metadata.
struct ClipRowView: View {
    let item: ClipItem
    let isSelected: Bool
    /// Pointer highlight only — deliberately does not change the selection, so
    /// Enter always pastes the row highlighted by the keyboard.
    var isHovered: Bool = false

    @State private var thumbnail: NSImage?

    var body: some View {
        HStack(spacing: 10) {
            leadingBadge

            VStack(alignment: .leading, spacing: 2) {
                Text(item.preview.isEmpty ? "（无内容）" : item.preview)
                    .font(DesignTokens.rowTitleFont)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 5) {
                    Text(item.kind.title)
                        .foregroundStyle(KindStyle.color(for: item.kind).opacity(0.95))
                    Text("·").foregroundStyle(.tertiary)
                    Text(RelativeTime.string(from: item.createdAt))
                    if let source = item.sourceApp, !source.isEmpty {
                        Text("·").foregroundStyle(.tertiary)
                        Text(source).lineLimit(1)
                    }
                }
                .font(DesignTokens.metaFont)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(height: 52)
        .background {
            RoundedRectangle(cornerRadius: DesignTokens.rowCorner, style: .continuous)
                .fill(rowFill)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.rowCorner, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(isSelected ? 0.28 : (isHovered ? 0.14 : 0)),
                            lineWidth: 0.5
                        )
                )
        }
        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.rowCorner, style: .continuous))
        .task(id: item.id) { loadThumbnailIfNeeded() }
        .contextMenu {
            Button("粘贴") { PasteCoordinator.shared.paste(item) }
            Button("仅复制") { PasteCoordinator.shared.copyOnly(item) }
            Divider()
            Button(item.isPinned ? "取消置顶" : "置顶") { ClipService.shared.togglePin(item) }
            Button("删除", role: .destructive) { ClipService.shared.delete(item) }
        }
    }

    private var rowFill: Color {
        if isSelected { return Color.accentColor.opacity(0.22) }
        if isHovered { return Color.white.opacity(0.07) }
        return .clear
    }

    @ViewBuilder
    private var leadingBadge: some View {
        if item.kind == .image, let thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 34, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5)
                )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(KindStyle.color(for: item.kind).opacity(0.16))
                Image(systemName: item.kind.symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KindStyle.color(for: item.kind))
            }
            .frame(width: 30, height: 30)
        }
    }

    private func loadThumbnailIfNeeded() {
        guard item.kind == .image, thumbnail == nil else { return }
        guard let url = ClipService.shared.blobURL(for: item),
              let image = NSImage(contentsOf: url) else { return }
        thumbnail = image
    }
}