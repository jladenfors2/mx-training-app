import SwiftUI


/// Lays out views in rows that wrap when the width runs out.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// All conditions as chips – tap to toggle.
struct ConditionPicker: View {
    @Binding var selection: Set<Condition>

    var body: some View {
        FlowLayout {
            ForEach(Condition.allCases) { condition in
                let isOn = selection.contains(condition)
                Button {
                    toggle(condition)
                } label: {
                    ConditionChipLabel(condition: condition)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(isOn ? Color.brand : Color(.tertiarySystemFill)))
                        .foregroundStyle(isOn ? .white : .secondary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    private func toggle(_ condition: Condition) {
        if selection.contains(condition) {
            selection.remove(condition)
        } else {
            selection.insert(condition)
            if let opposite = condition.opposite { selection.remove(opposite) }
        }
    }
}

/// Shows the selected conditions (read-only).
struct ConditionBadges: View {
    let conditions: [Condition]

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Condition.sorted(conditions)) { condition in
                ConditionChipLabel(condition: condition)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.brand.opacity(0.15)))
            }
        }
    }
}

/// Icon + text on one line. (`Label` gets list layout inside forms and wraps the text.)
private struct ConditionChipLabel: View {
    let condition: Condition

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: condition.symbol)
            Text(condition.label)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// Photo of the place from disk. Loaded in the background.
struct SessionPhoto: View {
    let fileName: String
    var thumbnailSize: CGFloat?

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(Color(.tertiarySystemFill))
            }
        }
        .task(id: fileName) {
            let name = fileName
            let side = thumbnailSize.map { $0 * 3 }
            image = await Task.detached(priority: .utility) {
                guard let full = PhotoStorage.load(name) else { return nil }
                guard let side else { return full }
                return full.preparingThumbnail(of: CGSize(width: side, height: side * full.size.height / full.size.width))
            }.value
        }
    }
}
