import SwiftUI

enum MeterTheme {
    static let surface = Color.black.opacity(0.94)
    static let signal = Color(red: 0.776, green: 1.0, blue: 0.29)
    static let text = Color.white.opacity(0.92)
    static let secondaryText = Color.white.opacity(0.48)
    static let rule = Color.white.opacity(0.14)
    static let inactive = Color.white.opacity(0.09)
    static let warning = Color(red: 1.0, green: 0.72, blue: 0.0)
    static let critical = Color(red: 1.0, green: 0.23, blue: 0.18)
}

struct ChamferedRectangle: Shape {
    var cut: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
        path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
        path.closeSubpath()
        return path
    }
}

struct SegmentRail: View {
    let value: Double?
    var segmentCount = 20

    private var filledSegments: Int {
        guard let value else { return 0 }
        return Int((value / 100 * Double(segmentCount)).rounded())
    }

    private var activeColor: Color {
        guard let value else { return MeterTheme.secondaryText }
        if value >= 90 { return MeterTheme.critical }
        if value >= 75 { return MeterTheme.warning }
        return MeterTheme.signal
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<segmentCount, id: \.self) { index in
                Rectangle()
                    .fill(index < filledSegments ? activeColor : MeterTheme.inactive)
                    .frame(height: index % 5 == 4 ? 8 : 5)
            }
        }
        .accessibilityLabel("占用率")
        .accessibilityValue(value.map { "\(Int($0.rounded()))%" } ?? "不可用")
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            var path = Path()
            for (index, value) in values.enumerated() {
                let x = CGFloat(index) / CGFloat(values.count - 1) * size.width
                let y = size.height - CGFloat(value / 100) * size.height
                if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(path, with: .color(color), lineWidth: 1.25)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(MeterTheme.rule).frame(height: 1)
        }
    }
}

extension Double {
    var meterText: String { "\(Int(rounded()))%" }
}
