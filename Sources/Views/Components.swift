import SwiftUI
import Charts

// Brand mark: ring + heartbeat, used in the top bar and drawer header.
struct Logo: View {
    var size: CGFloat = 26
    var body: some View {
        ZStack {
            Circle().stroke(Color.blue, lineWidth: size * 0.11)
            PulsePath()
                .stroke(Color(white: 0.85),
                        style: StrokeStyle(lineWidth: size * 0.08, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.62, height: size * 0.42)
        }
        .frame(width: size, height: size)
    }
}

struct PulsePath: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let xs: [CGFloat] = [0, 0.28, 0.42, 0.60, 0.72, 1]
        let ys: [CGFloat] = [0.5, 0.5, 0.18, 0.95, 0.5, 0.5]
        for i in xs.indices {
            let pt = CGPoint(x: r.minX + xs[i] * r.width, y: r.minY + ys[i] * r.height)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        return p
    }
}

struct StatTile: View {
    let value: String
    let label: String
    let color: Color
    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 26, weight: .semibold)).foregroundColor(color)
            Text(label).font(.caption).foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(color.opacity(0.13))
        .cornerRadius(14)
    }
}

struct RangeSelector: View {
    @Binding var range: ChartRange
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ChartRange.allCases) { r in
                    Text(r.rawValue)
                        .font(.footnote)
                        .foregroundColor(range == r ? .white : .gray)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(range == r ? Color.blue.opacity(0.25) : Color.clear)
                        .overlay(Capsule().stroke(range == r ? Color.blue : Color.gray.opacity(0.4), lineWidth: 1))
                        .clipShape(Capsule())
                        .onTapGesture { range = r }
                }
            }
        }
    }
}

struct HRLineChart: View {
    let points: [HRPoint]
    var color: Color = .blue
    var height: CGFloat = 180
    var body: some View {
        if points.isEmpty {
            Text("No data yet")
                .font(.footnote).foregroundColor(.gray)
                .frame(maxWidth: .infinity, minHeight: height)
        } else {
            Chart(points) { p in
                LineMark(x: .value("t", p.date), y: .value("hr", p.hr))
                    .foregroundStyle(color)
                    .interpolationMethod(.catmullRom)
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            .frame(height: height)
        }
    }
}

struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.footnote).foregroundColor(.gray)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.07))
        .cornerRadius(12)
    }
}
