import SwiftUI

extension RiderIcon {
    /// Badge colour – from the app's palette.
    var color: Color {
        switch self {
        case .tire, .chain, .boot: Color.brand
        case .handlebar, .brakeDisc, .numberPlate: Theme.lime
        case .piston, .fork: Theme.sign
        case .exhaust, .fuelCan: Color(hex: 0xE5534B)
        case .sprocket, .goggles: Color(hex: 0x89A0C5)
        case .sparkPlug, .helmet: Theme.sand
        }
    }

    var shape: RiderIconShape { RiderIconShape(icon: self) }
}

/// Round badge with the rider's icon.
struct RiderBadge: View {
    let icon: RiderIcon
    var size: CGFloat = 26

    var body: some View {
        ZStack {
            Circle().fill(icon.color)
            icon.shape
                .stroke(Theme.night, style: StrokeStyle(lineWidth: max(1, size * 0.042), lineCap: .round, lineJoin: .round))
                .padding(size * 0.16)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(icon.name)
    }
}

/// Name with an icon in front.
struct RiderName: View {
    let rider: Rider
    var badgeSize: CGFloat = 22

    var body: some View {
        HStack(spacing: 6) {
            RiderBadge(icon: rider.displayIcon, size: badgeSize)
            Text(rider.name)
        }
    }
}

struct RiderIconShape: Shape {
    let icon: RiderIcon

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        let origin = CGPoint(x: rect.midX - 12 * s, y: rect.midY - 12 * s)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * s, y: origin.y + y * s) }
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect {
            CGRect(x: origin.x + (x - r) * s, y: origin.y + (y - r) * s, width: 2 * r * s, height: 2 * r * s)
        }
        func box(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect {
            CGRect(x: origin.x + x0 * s, y: origin.y + y0 * s, width: (x1 - x0) * s, height: (y1 - y0) * s)
        }
        func line(_ path: inout Path, _ points: (CGFloat, CGFloat)...) {
            guard let first = points.first else { return }
            path.move(to: p(first.0, first.1))
            for point in points.dropFirst() { path.addLine(to: p(point.0, point.1)) }
        }
        func radial(_ path: inout Path, count: Int, from r0: CGFloat, to r1: CGFloat, offset: Double = 0) {
            for i in 0..<count {
                let a = Double(i) / Double(count) * 2 * .pi + offset
                path.move(to: p(12 + r0 * cos(a), 12 + r0 * sin(a)))
                path.addLine(to: p(12 + r1 * cos(a), 12 + r1 * sin(a)))
            }
        }

        var path = Path()
        switch icon {
        case .tire:
            path.addEllipse(in: circle(12, 12, 8.2))
            radial(&path, count: 14, from: 8.2, to: 10.6)
            path.addEllipse(in: circle(12, 12, 4.6))
            path.addEllipse(in: circle(12, 12, 1.2))

        case .handlebar:
            path.move(to: p(6, 8))
            path.addCurve(to: p(12, 12.5), control1: p(8, 8), control2: p(9.5, 12.5))
            path.addCurve(to: p(18, 8), control1: p(14.5, 12.5), control2: p(16, 8))
            line(&path, (2, 8), (6, 8))
            line(&path, (18, 8), (22, 8))
            line(&path, (8.6, 10.2), (15.4, 10.2))
            path.addRoundedRect(in: box(10.2, 12.5, 13.8, 15.2), cornerSize: CGSize(width: 0.8 * s, height: 0.8 * s))
            line(&path, (12, 15.2), (12, 20))
            line(&path, (5.2, 9), (2.6, 11.6))
            line(&path, (18.8, 9), (21.4, 11.6))

        case .piston:
            path.addRoundedRect(in: box(6, 2.5, 18, 11.5), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s))
            line(&path, (6, 5), (18, 5))
            line(&path, (6, 7), (18, 7))
            path.addEllipse(in: circle(12, 9.4, 1.2))
            line(&path, (11, 11.5), (10.6, 16.6))
            line(&path, (13, 11.5), (13.4, 16.6))
            path.addEllipse(in: circle(12, 18.8, 2.8))
            path.addEllipse(in: circle(12, 18.8, 0.9))

        case .exhaust:
            path.move(to: p(2.5, 4))
            path.addCurve(to: p(9, 13.5), control1: p(3.5, 10), control2: p(5.5, 13.5))
            line(&path, (9, 13.5), (12.5, 13.5))
            path.move(to: p(2.5, 7.2))
            path.addCurve(to: p(9, 16), control1: p(3.6, 13), control2: p(6, 16))
            line(&path, (9, 16), (12.5, 16))
            path.addRoundedRect(in: box(12.5, 11, 20.5, 18.5), cornerSize: CGSize(width: 1.6 * s, height: 1.6 * s))
            line(&path, (15.2, 11), (15.2, 18.5))
            line(&path, (18.2, 11), (18.2, 18.5))
            line(&path, (20.5, 14.75), (22.5, 14.75))

        case .sprocket:
            let teeth = 12
            for i in 0..<teeth {
                let step = 2 * Double.pi / Double(teeth)
                let a = Double(i) * step
                let points: [(Double, CGFloat)] = [
                    (a - step * 0.5, 8), (a - step * 0.22, 8), (a - step * 0.14, 10.4),
                    (a + step * 0.14, 10.4), (a + step * 0.22, 8),
                ]
                for (j, point) in points.enumerated() {
                    let pt = p(12 + point.1 * cos(point.0), 12 + point.1 * sin(point.0))
                    if i == 0 && j == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
            }
            path.closeSubpath()
            path.addEllipse(in: circle(12, 12, 2.6))
            for i in 0..<4 {
                let a = Double(i) * .pi / 2 + .pi / 4
                path.addEllipse(in: circle(12 + 5.2 * cos(a), 12 + 5.2 * sin(a), 0.9))
            }

        case .sparkPlug:
            path.addRoundedRect(in: box(11, 1.5, 13, 4), cornerSize: CGSize(width: 0.4 * s, height: 0.4 * s))
            path.addRoundedRect(in: box(9.6, 4, 14.4, 10), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s))
            line(&path, (9.6, 6), (14.4, 6))
            line(&path, (9.6, 8), (14.4, 8))
            path.addRect(box(8, 10, 16, 13.6))
            path.addRect(box(10, 13.6, 14, 18.6))
            line(&path, (10, 15.3), (14, 15.3))
            line(&path, (10, 17), (14, 17))
            line(&path, (12, 18.6), (12, 20.6))
            line(&path, (13.6, 18.6), (13.6, 21.8), (11.4, 21.8))

        case .helmet:
            path.move(to: p(5, 17.5))
            path.addCurve(to: p(6, 7.5), control1: p(3.4, 13.5), control2: p(3.8, 9.5))
            path.addCurve(to: p(15, 4.5), control1: p(8, 5), control2: p(12, 4))
            path.addLine(to: p(21.5, 6.2))
            path.addLine(to: p(19.4, 8.6))
            path.addLine(to: p(16.4, 8.6))
            path.addCurve(to: p(19.6, 15), control1: p(17.6, 10.5), control2: p(19.6, 12.5))
            path.addLine(to: p(17, 19))
            path.addLine(to: p(8, 19))
            path.closeSubpath()
            path.addRoundedRect(in: box(11.2, 9.6, 16.4, 13.2), cornerSize: CGSize(width: 1.4 * s, height: 1.4 * s))

        case .goggles:
            line(&path, (1.5, 12), (3.6, 12))
            line(&path, (20.4, 12), (22.5, 12))
            path.move(to: p(3.6, 9.5))
            path.addCurve(to: p(20.4, 9.5), control1: p(7, 6.6), control2: p(17, 6.6))
            path.addLine(to: p(20.4, 14.2))
            path.addCurve(to: p(14, 16), control1: p(19.6, 16.4), control2: p(15.6, 16.6))
            path.addCurve(to: p(10, 16), control1: p(13, 13.4), control2: p(11, 13.4))
            path.addCurve(to: p(3.6, 14.2), control1: p(8.4, 16.6), control2: p(4.4, 16.4))
            path.closeSubpath()
            path.move(to: p(6, 10.4))
            path.addCurve(to: p(18, 10.4), control1: p(9, 8.8), control2: p(15, 8.8))

        case .brakeDisc:
            path.addEllipse(in: circle(12, 12, 9.4))
            path.addEllipse(in: circle(12, 12, 4.2))
            for i in 0..<10 {
                let a = Double(i) / 10 * 2 * .pi
                path.addEllipse(in: circle(12 + 6.9 * cos(a), 12 + 6.9 * sin(a), 0.75))
            }
            for i in 0..<5 {
                let a = Double(i) / 5 * 2 * .pi - .pi / 2
                path.addEllipse(in: circle(12 + 2.4 * cos(a), 12 + 2.4 * sin(a), 0.45))
            }

        case .chain:
            path.addRoundedRect(in: box(2, 7.5, 14, 16.5), cornerSize: CGSize(width: 4.5 * s, height: 4.5 * s))
            path.addRoundedRect(in: box(10, 7.5, 22, 16.5), cornerSize: CGSize(width: 4.5 * s, height: 4.5 * s))
            for x in [6.5, 12, 17.5] as [CGFloat] {
                path.addEllipse(in: circle(x, 12, 1.3))
            }

        case .fork:
            line(&path, (8, 2.5), (8, 12))
            line(&path, (16, 2.5), (16, 12))
            path.addRoundedRect(in: box(6.6, 12, 9.4, 19.5), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s))
            path.addRoundedRect(in: box(14.6, 12, 17.4, 19.5), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s))
            line(&path, (5.5, 4.6), (18.5, 4.6))
            line(&path, (6, 8.6), (18, 8.6))
            line(&path, (12, 4.6), (12, 8.6))
            line(&path, (8, 20.5), (16, 20.5))
            path.addEllipse(in: circle(12, 20.5, 1.4))

        case .boot:
            path.move(to: p(6.5, 2))
            path.addLine(to: p(14, 2))
            path.addLine(to: p(14.4, 13.4))
            path.addCurve(to: p(21, 17.6), control1: p(17.6, 13.8), control2: p(21, 15))
            path.addLine(to: p(21, 21))
            path.addLine(to: p(5.6, 21))
            path.addLine(to: p(5.6, 15))
            path.closeSubpath()
            line(&path, (6.3, 6), (14.1, 6))
            line(&path, (6.1, 10), (14.3, 10))
            line(&path, (5.8, 14), (16.4, 14.6))
            line(&path, (5.6, 19), (21, 19))

        case .fuelCan:
            path.addRoundedRect(in: box(4.5, 6.5, 19.5, 21.5), cornerSize: CGSize(width: 2 * s, height: 2 * s))
            path.addRoundedRect(in: box(6.5, 2.5, 12.5, 6.5), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s))
            line(&path, (15, 6.5), (18, 2.5), (19.6, 3.6))
            line(&path, (8, 11), (16, 17.5))
            line(&path, (16, 11), (8, 17.5))

        case .numberPlate:
            path.move(to: p(4.5, 3))
            path.addLine(to: p(19.5, 3))
            path.addLine(to: p(20.6, 14))
            path.addCurve(to: p(12, 21), control1: p(19.6, 18.6), control2: p(15.6, 21))
            path.addCurve(to: p(3.4, 14), control1: p(8.4, 21), control2: p(4.4, 18.6))
            path.closeSubpath()
            line(&path, (10.4, 8.4), (12.8, 7), (12.8, 16))
            line(&path, (10.6, 16), (15, 16))
        }
        return path
    }
}

/// Grid with all icons – tap to choose.
struct RiderIconPicker: View {
    let riderName: String
    let selection: RiderIcon
    /// Icons that other riders in the session already have.
    var taken: Set<RiderIcon> = []
    let onSelect: (RiderIcon) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 12)], spacing: 16) {
                    ForEach(RiderIcon.allCases) { icon in
                        Button {
                            onSelect(icon)
                            dismiss()
                        } label: {
                            VStack(spacing: 6) {
                                RiderBadge(icon: icon, size: 56)
                                    .overlay {
                                        if icon == selection {
                                            Circle().stroke(.white, lineWidth: 3).padding(-4)
                                        }
                                    }
                                    .opacity(taken.contains(icon) && icon != selection ? 0.45 : 1)
                                Text(icon.name)
                                    .font(.caption)
                                    .foregroundStyle(icon == selection ? .primary : .secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
                if !taken.isEmpty {
                    Text("Dimmed icons are already used by someone else in the session.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }
            }
            .background { MediaBackground() }
            .navigationTitle("Icon for \(riderName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
