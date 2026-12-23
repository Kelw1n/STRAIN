import SwiftUI
import Charts

enum BetaFormat {
    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.locale(Locale(identifier: "ru_RU")).day().month(.abbreviated))
    }
    static func number(_ number: Double) -> String {
        number.formatted(.number.locale(Locale(identifier: "ru_RU")).precision(.fractionLength(0...2)))
    }
}

struct BetaCanvas<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content() }
                .padding(.horizontal, 16).padding(.vertical, 12).padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .background {
            RadialGradient(colors: [Theme.accent.opacity(0.14), .clear], center: .topTrailing, startRadius: 0, endRadius: 370)
                .background(Color.canvas).ignoresSafeArea()
        }
        .buttonStyle(.plain)
    }
}

extension View {
    func betaPanel(_ color: Color = Theme.accent) -> some View {
        self.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 26).fill(Color.primary.opacity(0.055))
                    .overlay(RoundedRectangle(cornerRadius: 26).fill(
                        LinearGradient(colors: [color.opacity(0.11), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)))
            }
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color.primary.opacity(0.085)))
    }
    func betaAction() -> some View {
        self.font(.headline).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
            .background(Theme.accent, in: Capsule()).foregroundStyle(Color.black)
    }
    func betaField() -> some View {
        self.padding(.horizontal, 15).frame(minHeight: 50)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
    }
    @ViewBuilder func betaGlass() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(.thinMaterial, in: Capsule())
        }
        #else
        self.background(.thinMaterial, in: Capsule())
        #endif
    }
}

struct BetaTrend: View {
    let values: [Double]
    let unit: String
    var body: some View {
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max(1, (high - low) * 0.2)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Динамика").font(.headline)
                Spacer()
                let delta = (values.last ?? 0) - (values.first ?? 0)
                Text(verbatim: (delta > 0 ? "+" : "") + BetaFormat.number(delta) + " " + unit)
                    .monospacedDigit().foregroundStyle(Theme.accent)
            }
            if values.count > 1 {
                Chart(values.indices, id: \.self) { i in
                    AreaMark(x: .value("Запись", i), yStart: .value("Мин", low-pad), yEnd: .value("Значение", values[i]))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.32), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Запись", i), y: .value("Значение", values[i]))
                        .foregroundStyle(Theme.accent).lineStyle(StrokeStyle(lineWidth: 3, lineJoin: .round))
                    PointMark(x: .value("Запись", i), y: .value("Значение", values[i]))
                        .foregroundStyle(Theme.accent).symbolSize(i == values.count - 1 ? 60 : 16)
                }.chartXAxis(.hidden).chartYScale(domain: (low-pad)...(high+pad)).frame(height: 126)
            } else {
                Text("График появится после второго замера.").font(.subheadline).foregroundStyle(.secondary)
            }
        }.betaPanel()
    }
}
