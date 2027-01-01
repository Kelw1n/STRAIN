import SwiftUI

// MARK: - Детализированная 2D-карта тела и экран восстановления (STRAIN 3.2)

enum BodySide: String, CaseIterable, Identifiable {
    case front
    case back

    var id: String { rawValue }

    var title: String {
        switch self {
        case .front: return "Спереди"
        case .back: return "Сзади"
        }
    }
}

enum BodyVisualMode {
    case recovery(BodyRecoverySnapshot, selected: BodyRegion?)
    case worked(primary: Set<BodyRegion>, secondary: Set<BodyRegion>)
}

/// Детализированный атлетичный векторный силуэт с разделёнными мышечными головками
/// и объёмным 3D-затенением. Отлично читается и в миниатюре 40 pt, и на полном экране.
struct AnatomicalBodyView: View {
    let side: BodySide
    let mode: BodyVisualMode
    var showSilhouetteBase: Bool = true
    var glowIntensity: Double = 0.0
    var onSelect: ((BodyRegion) -> Void)? = nil

    private var isCompact: Bool { onSelect == nil }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let regions = side == .front ? Self.frontRegions : Self.backRegions
            let headScale = max(0.45, min(1.3, size.height / 180.0))

            ZStack {
                if showSilhouetteBase {
                    headAndBodyShell(in: size, lineScale: headScale)
                }

                ForEach(regions, id: \.self) { region in
                    let heads = muscleSubPaths(region, side: side, in: size)
                    let style = visualStyle(for: region, lineScale: headScale)

                    ZStack {
                        ForEach(Array(heads.enumerated()), id: \.offset) { _, headPath in
                            ZStack {
                                headPath
                                    .fill(style.fillGradient)
                                    .shadow(color: style.glow.opacity(glowIntensity), radius: style.glowRadius)
                                // Тонкая анатомическая грань между головками мышц.
                                headPath
                                    .stroke(style.seamColor, lineWidth: style.seamWidth)
                                if style.rimWidth > 0 {
                                    headPath
                                        .stroke(style.rimColor, lineWidth: style.rimWidth)
                                }
                            }
                            .contentShape(headPath)
                            .onTapGesture {
                                guard let onSelect else { return }
                                UISelectionFeedbackGenerator().selectionChanged()
                                onSelect(region)
                            }
                        }
                    }
                }
            }
        }
        .aspectRatio(0.48, contentMode: .fit)
    }

    private struct RegionStyle {
        let fillGradient: LinearGradient
        let seamColor: Color
        let seamWidth: CGFloat
        let rimColor: Color
        let rimWidth: CGFloat
        let glow: Color
        let glowRadius: CGFloat
    }

    private func visualStyle(for region: BodyRegion, lineScale: CGFloat) -> RegionStyle {
        func sculpted(_ top: Color, _ bottom: Color) -> LinearGradient {
            LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        }

        let darkSeam = Color.black.opacity(0.34)
        let seamWidth = max(0.45, 0.75 * lineScale)

        switch mode {
        case .recovery(let snapshot, let selected):
            let state = snapshot.state(for: region)
            let isSelected = selected == region
            let grad: LinearGradient
            let glow: Color
            let radius: CGFloat
            let activeRim: Color

            if state.recoveryPercent < 55 {
                grad = sculpted(Theme.accent.opacity(0.98), Theme.accentDeep.opacity(0.86))
                glow = Theme.accent.opacity(0.55)
                radius = (isSelected ? 10 : 6) * lineScale
                activeRim = Color.white.opacity(0.24)
            } else if state.recoveryPercent < 85 {
                grad = sculpted(Theme.warning.opacity(0.90), Theme.warning.opacity(0.60))
                glow = Theme.warning.opacity(0.32)
                radius = (isSelected ? 7 : 3) * lineScale
                activeRim = Color.white.opacity(0.16)
            } else if state.weeklySets >= 1 {
                grad = sculpted(Theme.success.opacity(0.46), Theme.success.opacity(0.22))
                glow = Theme.success.opacity(0.16)
                radius = (isSelected ? 6 : 0) * lineScale
                activeRim = Theme.success.opacity(0.28)
            } else {
                grad = sculpted(Color.ink.opacity(0.20), Color.ink.opacity(0.10))
                glow = .clear
                radius = 0
                activeRim = Color.ink.opacity(0.06)
            }

            if isSelected {
                return RegionStyle(
                    fillGradient: grad,
                    seamColor: darkSeam,
                    seamWidth: seamWidth,
                    rimColor: .ink,
                    rimWidth: max(1.1, 1.8 * lineScale),
                    glow: glow,
                    glowRadius: radius
                )
            } else if state.inTodayPlan {
                return RegionStyle(
                    fillGradient: grad,
                    seamColor: darkSeam,
                    seamWidth: seamWidth,
                    rimColor: Theme.accent.opacity(0.72),
                    rimWidth: max(0.65, 1.0 * lineScale),
                    glow: glow,
                    glowRadius: radius
                )
            } else {
                return RegionStyle(
                    fillGradient: grad,
                    seamColor: darkSeam,
                    seamWidth: seamWidth,
                    rimColor: activeRim,
                    rimWidth: max(0.25, 0.45 * lineScale),
                    glow: glow,
                    glowRadius: radius
                )
            }

        case .worked(let primary, let secondary):
            if primary.contains(region) {
                return RegionStyle(
                    fillGradient: sculpted(Theme.accent, Theme.accentDeep),
                    seamColor: Color.black.opacity(0.30),
                    seamWidth: seamWidth,
                    rimColor: Color.white.opacity(0.30),
                    rimWidth: max(0.4, 0.7 * lineScale),
                    glow: Theme.accent.opacity(0.62),
                    glowRadius: (isCompact ? 5 : 8) * lineScale
                )
            } else if secondary.contains(region) {
                return RegionStyle(
                    fillGradient: sculpted(Theme.accent.opacity(0.55), Theme.accentDeep.opacity(0.32)),
                    seamColor: Color.black.opacity(0.26),
                    seamWidth: seamWidth,
                    rimColor: Theme.accent.opacity(0.48),
                    rimWidth: max(0.3, 0.55 * lineScale),
                    glow: Theme.accent.opacity(0.26),
                    glowRadius: (isCompact ? 2.5 : 4) * lineScale
                )
            } else {
                return RegionStyle(
                    fillGradient: sculpted(Color.ink.opacity(0.16), Color.ink.opacity(0.08)),
                    seamColor: Color.black.opacity(0.24),
                    seamWidth: max(0.3, 0.55 * lineScale),
                    rimColor: Color.ink.opacity(0.05),
                    rimWidth: 0.25,
                    glow: .clear,
                    glowRadius: 0
                )
            }
        }
    }

    // MARK: - Атлетичный базовый контур

    @ViewBuilder
    private func headAndBodyShell(in size: CGSize, lineScale: CGFloat) -> some View {
        let head = headPath(in: size)
        let body = bodyShellPath(in: size)
        let shellFill = LinearGradient(
            colors: [Color.ink.opacity(0.105), Color.ink.opacity(0.048)],
            startPoint: .top,
            endPoint: .bottom
        )
        let rim = Color.ink.opacity(0.16)
        let spineLine = Path { p in
            p.move(to: CGPoint(x: size.width * 0.5, y: size.height * 0.145))
            p.addLine(to: CGPoint(x: size.width * 0.5, y: size.height * 0.495))
        }

        ZStack {
            head.fill(shellFill)
            head.stroke(rim, lineWidth: max(0.55, 0.9 * lineScale))
            body.fill(shellFill)
            body.stroke(rim, lineWidth: max(0.55, 0.9 * lineScale))
            if side == .back {
                spineLine.stroke(Color.black.opacity(0.26), lineWidth: max(0.6, 1.1 * lineScale))
            }
        }
        .allowsHitTesting(false)
    }

    private func headPath(in size: CGSize) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * size.width, y: y * size.height)
        }
        var p = Path()
        p.move(to: pt(0.50, 0.018))
        p.addCurve(to: pt(0.618, 0.064), control1: pt(0.575, 0.018), control2: pt(0.620, 0.036))
        p.addCurve(to: pt(0.562, 0.118), control1: pt(0.616, 0.095), control2: pt(0.592, 0.114))
        p.addQuadCurve(to: pt(0.438, 0.118), control: pt(0.50, 0.130))
        p.addCurve(to: pt(0.382, 0.064), control1: pt(0.408, 0.114), control2: pt(0.384, 0.095))
        p.addCurve(to: pt(0.50, 0.018), control1: pt(0.380, 0.036), control2: pt(0.425, 0.018))
        p.closeSubpath()
        return p
    }

    private func bodyShellPath(in size: CGSize) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * size.width, y: y * size.height)
        }

        var path = Path()
        // Шея → трапеции → дельты → руки → кисти → торс V-taper → ноги → стопы
        path.move(to: pt(0.432, 0.120))
        path.addQuadCurve(to: pt(0.398, 0.152), control: pt(0.426, 0.140))
        path.addQuadCurve(to: pt(0.195, 0.184), control: pt(0.285, 0.158))
        // Левая рука (наружный контур)
        path.addQuadCurve(to: pt(0.145, 0.255), control: pt(0.152, 0.212))
        path.addQuadCurve(to: pt(0.118, 0.345), control: pt(0.126, 0.300))
        path.addQuadCurve(to: pt(0.080, 0.448), control: pt(0.092, 0.395))
        // Левая кисть
        path.addQuadCurve(to: pt(0.052, 0.510), control: pt(0.056, 0.478))
        path.addQuadCurve(to: pt(0.086, 0.528), control: pt(0.062, 0.532))
        path.addQuadCurve(to: pt(0.118, 0.492), control: pt(0.106, 0.518))
        // Левая рука (внутренний контур)
        path.addQuadCurve(to: pt(0.182, 0.390), control: pt(0.156, 0.445))
        path.addQuadCurve(to: pt(0.258, 0.278), control: pt(0.222, 0.335))
        // V-образный торс и талия
        path.addQuadCurve(to: pt(0.292, 0.390), control: pt(0.272, 0.336))
        path.addQuadCurve(to: pt(0.298, 0.446), control: pt(0.304, 0.418))
        // Таз и наружный контур бедра
        path.addQuadCurve(to: pt(0.248, 0.562), control: pt(0.248, 0.496))
        path.addQuadCurve(to: pt(0.268, 0.695), control: pt(0.246, 0.630))
        // Колено и голень
        path.addQuadCurve(to: pt(0.280, 0.742), control: pt(0.278, 0.718))
        path.addQuadCurve(to: pt(0.266, 0.818), control: pt(0.254, 0.778))
        path.addQuadCurve(to: pt(0.290, 0.916), control: pt(0.274, 0.870))
        // Стопа левая
        path.addQuadCurve(to: pt(0.254, 0.968), control: pt(0.268, 0.946))
        path.addQuadCurve(to: pt(0.356, 0.974), control: pt(0.302, 0.980))
        path.addQuadCurve(to: pt(0.382, 0.922), control: pt(0.376, 0.952))
        // Внутренняя сторона левой ноги
        path.addQuadCurve(to: pt(0.412, 0.808), control: pt(0.402, 0.868))
        path.addQuadCurve(to: pt(0.412, 0.735), control: pt(0.422, 0.768))
        path.addQuadCurve(to: pt(0.466, 0.542), control: pt(0.446, 0.642))
        path.addQuadCurve(to: pt(0.534, 0.542), control: pt(0.500, 0.520))
        // Внутренняя сторона правой ноги
        path.addQuadCurve(to: pt(0.588, 0.735), control: pt(0.554, 0.642))
        path.addQuadCurve(to: pt(0.588, 0.808), control: pt(0.578, 0.768))
        path.addQuadCurve(to: pt(0.618, 0.922), control: pt(0.598, 0.868))
        // Стопа правая
        path.addQuadCurve(to: pt(0.644, 0.974), control: pt(0.624, 0.952))
        path.addQuadCurve(to: pt(0.746, 0.968), control: pt(0.698, 0.980))
        path.addQuadCurve(to: pt(0.710, 0.916), control: pt(0.732, 0.946))
        // Наружная сторона правой ноги
        path.addQuadCurve(to: pt(0.734, 0.818), control: pt(0.726, 0.870))
        path.addQuadCurve(to: pt(0.720, 0.742), control: pt(0.746, 0.778))
        path.addQuadCurve(to: pt(0.732, 0.695), control: pt(0.722, 0.718))
        path.addQuadCurve(to: pt(0.752, 0.562), control: pt(0.754, 0.630))
        // Правый бок
        path.addQuadCurve(to: pt(0.702, 0.446), control: pt(0.752, 0.496))
        path.addQuadCurve(to: pt(0.708, 0.390), control: pt(0.696, 0.418))
        path.addQuadCurve(to: pt(0.742, 0.278), control: pt(0.728, 0.336))
        // Правая рука (внутренняя)
        path.addQuadCurve(to: pt(0.818, 0.390), control: pt(0.778, 0.335))
        path.addQuadCurve(to: pt(0.882, 0.492), control: pt(0.844, 0.445))
        // Правая кисть
        path.addQuadCurve(to: pt(0.914, 0.528), control: pt(0.894, 0.518))
        path.addQuadCurve(to: pt(0.948, 0.510), control: pt(0.938, 0.532))
        // Правая рука (наружная)
        path.addQuadCurve(to: pt(0.920, 0.448), control: pt(0.944, 0.478))
        path.addQuadCurve(to: pt(0.882, 0.345), control: pt(0.908, 0.395))
        path.addQuadCurve(to: pt(0.855, 0.255), control: pt(0.874, 0.300))
        path.addQuadCurve(to: pt(0.805, 0.184), control: pt(0.848, 0.212))
        path.addQuadCurve(to: pt(0.602, 0.152), control: pt(0.715, 0.158))
        path.addQuadCurve(to: pt(0.568, 0.120), control: pt(0.574, 0.140))
        path.closeSubpath()
        return path
    }

    // MARK: - Многоголовочная анатомия мышц

    private static let frontRegions: [BodyRegion] = [
        .shoulders, .chest, .biceps, .forearms, .abs, .quads, .calves
    ]

    private static let backRegions: [BodyRegion] = [
        .shoulders, .back, .triceps, .forearms, .glutes, .hamstrings, .calves
    ]

    private func muscleSubPaths(_ region: BodyRegion, side: BodySide, in size: CGSize) -> [Path] {
        polygons(for: region, side: side).map { smoothRoundedPolygon($0, in: size) }
    }

    private func mirror(_ poly: [CGPoint]) -> [CGPoint] {
        poly.map { CGPoint(x: 1.0 - $0.x, y: $0.y) }
    }

    private func bilateral(_ left: [CGPoint]) -> [[CGPoint]] {
        [left, mirror(left)]
    }

    private func bilateralAll(_ heads: [[CGPoint]]) -> [[CGPoint]] {
        heads + heads.map(mirror)
    }

    private func polygons(for region: BodyRegion, side: BodySide) -> [[CGPoint]] {
        switch (side, region) {
        // MARK: Вид спереди
        case (.front, .shoulders):
            return bilateralAll([
                // Передняя дельта
                [
                    CGPoint(x: 0.308, y: 0.175),
                    CGPoint(x: 0.242, y: 0.186),
                    CGPoint(x: 0.218, y: 0.232),
                    CGPoint(x: 0.258, y: 0.256),
                    CGPoint(x: 0.312, y: 0.212)
                ],
                // Средняя дельта (наружный купол)
                [
                    CGPoint(x: 0.240, y: 0.188),
                    CGPoint(x: 0.184, y: 0.205),
                    CGPoint(x: 0.168, y: 0.255),
                    CGPoint(x: 0.204, y: 0.274),
                    CGPoint(x: 0.224, y: 0.232)
                ],
                // Верхняя трапеция (воротник спереди)
                [
                    CGPoint(x: 0.432, y: 0.136),
                    CGPoint(x: 0.352, y: 0.162),
                    CGPoint(x: 0.318, y: 0.176),
                    CGPoint(x: 0.402, y: 0.178)
                ]
            ])

        case (.front, .chest):
            return bilateralAll([
                // Ключичный (верхний) пучок груди
                [
                    CGPoint(x: 0.490, y: 0.188),
                    CGPoint(x: 0.352, y: 0.184),
                    CGPoint(x: 0.308, y: 0.214),
                    CGPoint(x: 0.348, y: 0.232),
                    CGPoint(x: 0.486, y: 0.226)
                ],
                // Грудинный (нижний) пучок груди
                [
                    CGPoint(x: 0.486, y: 0.230),
                    CGPoint(x: 0.342, y: 0.234),
                    CGPoint(x: 0.296, y: 0.224),
                    CGPoint(x: 0.304, y: 0.280),
                    CGPoint(x: 0.398, y: 0.298),
                    CGPoint(x: 0.486, y: 0.286)
                ]
            ])

        case (.front, .abs):
            return bilateralAll([
                // Верхний кубик пресса
                [
                    CGPoint(x: 0.492, y: 0.306),
                    CGPoint(x: 0.412, y: 0.308),
                    CGPoint(x: 0.410, y: 0.352),
                    CGPoint(x: 0.492, y: 0.350)
                ],
                // Средний кубик пресса
                [
                    CGPoint(x: 0.492, y: 0.358),
                    CGPoint(x: 0.412, y: 0.360),
                    CGPoint(x: 0.414, y: 0.404),
                    CGPoint(x: 0.492, y: 0.402)
                ],
                // Нижний кубик пресса
                [
                    CGPoint(x: 0.492, y: 0.410),
                    CGPoint(x: 0.418, y: 0.412),
                    CGPoint(x: 0.432, y: 0.474),
                    CGPoint(x: 0.492, y: 0.488)
                ],
                // Зубчатая / верхняя косая мышца
                [
                    CGPoint(x: 0.394, y: 0.308),
                    CGPoint(x: 0.302, y: 0.294),
                    CGPoint(x: 0.308, y: 0.356),
                    CGPoint(x: 0.392, y: 0.368)
                ],
                // Нижняя косая мышца живота
                [
                    CGPoint(x: 0.396, y: 0.376),
                    CGPoint(x: 0.312, y: 0.368),
                    CGPoint(x: 0.312, y: 0.440),
                    CGPoint(x: 0.398, y: 0.464)
                ]
            ])

        case (.front, .biceps):
            return bilateralAll([
                // Длинная (наружная) головка
                [
                    CGPoint(x: 0.205, y: 0.278),
                    CGPoint(x: 0.160, y: 0.274),
                    CGPoint(x: 0.142, y: 0.340),
                    CGPoint(x: 0.174, y: 0.368),
                    CGPoint(x: 0.202, y: 0.328)
                ],
                // Короткая (внутренняя) головка
                [
                    CGPoint(x: 0.258, y: 0.268),
                    CGPoint(x: 0.214, y: 0.278),
                    CGPoint(x: 0.184, y: 0.358),
                    CGPoint(x: 0.218, y: 0.362),
                    CGPoint(x: 0.246, y: 0.312)
                ]
            ])

        case (.front, .forearms):
            return bilateralAll([
                // Плечелучевая (наружный гребень)
                [
                    CGPoint(x: 0.158, y: 0.372),
                    CGPoint(x: 0.126, y: 0.372),
                    CGPoint(x: 0.090, y: 0.456),
                    CGPoint(x: 0.114, y: 0.468),
                    CGPoint(x: 0.144, y: 0.415)
                ],
                // Сгибатели (внутреннее брюшко)
                [
                    CGPoint(x: 0.194, y: 0.374),
                    CGPoint(x: 0.164, y: 0.376),
                    CGPoint(x: 0.122, y: 0.464),
                    CGPoint(x: 0.142, y: 0.474),
                    CGPoint(x: 0.178, y: 0.422)
                ]
            ])

        case (.front, .quads):
            return bilateralAll([
                // Латеральная широкая (внешнее крыло бедра)
                [
                    CGPoint(x: 0.320, y: 0.486),
                    CGPoint(x: 0.268, y: 0.520),
                    CGPoint(x: 0.260, y: 0.618),
                    CGPoint(x: 0.292, y: 0.692),
                    CGPoint(x: 0.326, y: 0.682),
                    CGPoint(x: 0.336, y: 0.575)
                ],
                // Прямая мышца бедра (центральный столбик)
                [
                    CGPoint(x: 0.398, y: 0.502),
                    CGPoint(x: 0.338, y: 0.492),
                    CGPoint(x: 0.338, y: 0.612),
                    CGPoint(x: 0.354, y: 0.692),
                    CGPoint(x: 0.388, y: 0.684),
                    CGPoint(x: 0.408, y: 0.585)
                ],
                // Медиальная широкая (капля VMO у колена)
                [
                    CGPoint(x: 0.448, y: 0.558),
                    CGPoint(x: 0.412, y: 0.592),
                    CGPoint(x: 0.394, y: 0.686),
                    CGPoint(x: 0.428, y: 0.710),
                    CGPoint(x: 0.446, y: 0.662)
                ]
            ])

        case (.front, .calves):
            return bilateralAll([
                // Передняя большеберцовая (голень)
                [
                    CGPoint(x: 0.318, y: 0.742),
                    CGPoint(x: 0.284, y: 0.780),
                    CGPoint(x: 0.294, y: 0.878),
                    CGPoint(x: 0.328, y: 0.888),
                    CGPoint(x: 0.336, y: 0.798)
                ],
                // Медиальная икроножная (внутренняя выпуклость)
                [
                    CGPoint(x: 0.392, y: 0.742),
                    CGPoint(x: 0.348, y: 0.744),
                    CGPoint(x: 0.344, y: 0.848),
                    CGPoint(x: 0.372, y: 0.878),
                    CGPoint(x: 0.408, y: 0.798)
                ]
            ])

        // MARK: Вид сзади
        case (.back, .shoulders):
            return bilateralAll([
                // Задняя дельта
                [
                    CGPoint(x: 0.308, y: 0.178),
                    CGPoint(x: 0.232, y: 0.186),
                    CGPoint(x: 0.205, y: 0.236),
                    CGPoint(x: 0.258, y: 0.258),
                    CGPoint(x: 0.318, y: 0.220)
                ],
                // Наружный край дельты
                [
                    CGPoint(x: 0.232, y: 0.188),
                    CGPoint(x: 0.182, y: 0.208),
                    CGPoint(x: 0.168, y: 0.256),
                    CGPoint(x: 0.204, y: 0.270),
                    CGPoint(x: 0.214, y: 0.236)
                ]
            ])

        case (.back, .back):
            return [
                // Ромб трапеции (верх и середина)
                [
                    CGPoint(x: 0.500, y: 0.138),
                    CGPoint(x: 0.388, y: 0.162),
                    CGPoint(x: 0.342, y: 0.200),
                    CGPoint(x: 0.422, y: 0.264),
                    CGPoint(x: 0.500, y: 0.286),
                    CGPoint(x: 0.578, y: 0.264),
                    CGPoint(x: 0.658, y: 0.200),
                    CGPoint(x: 0.612, y: 0.162)
                ]
            ] + bilateralAll([
                // Подостная / круглая (лопатка)
                [
                    CGPoint(x: 0.408, y: 0.232),
                    CGPoint(x: 0.324, y: 0.224),
                    CGPoint(x: 0.304, y: 0.278),
                    CGPoint(x: 0.388, y: 0.296),
                    CGPoint(x: 0.426, y: 0.268)
                ],
                // Широчайшая мышца спины (крыло V-taper)
                [
                    CGPoint(x: 0.436, y: 0.282),
                    CGPoint(x: 0.302, y: 0.278),
                    CGPoint(x: 0.284, y: 0.335),
                    CGPoint(x: 0.320, y: 0.415),
                    CGPoint(x: 0.404, y: 0.438),
                    CGPoint(x: 0.432, y: 0.365)
                ],
                // Разгибатель позвоночника (поясничный столбик)
                [
                    CGPoint(x: 0.490, y: 0.298),
                    CGPoint(x: 0.440, y: 0.306),
                    CGPoint(x: 0.436, y: 0.428),
                    CGPoint(x: 0.490, y: 0.442)
                ]
            ])

        case (.back, .triceps):
            return bilateralAll([
                // Латеральная головка (подкова снаружи)
                [
                    CGPoint(x: 0.206, y: 0.274),
                    CGPoint(x: 0.162, y: 0.274),
                    CGPoint(x: 0.140, y: 0.338),
                    CGPoint(x: 0.172, y: 0.368),
                    CGPoint(x: 0.206, y: 0.328)
                ],
                // Длинная головка (внутренняя часть руки)
                [
                    CGPoint(x: 0.258, y: 0.264),
                    CGPoint(x: 0.214, y: 0.276),
                    CGPoint(x: 0.184, y: 0.362),
                    CGPoint(x: 0.218, y: 0.364),
                    CGPoint(x: 0.250, y: 0.312)
                ]
            ])

        case (.back, .forearms):
            return bilateralAll([
                [
                    CGPoint(x: 0.162, y: 0.372),
                    CGPoint(x: 0.126, y: 0.374),
                    CGPoint(x: 0.090, y: 0.456),
                    CGPoint(x: 0.114, y: 0.468),
                    CGPoint(x: 0.146, y: 0.415)
                ],
                [
                    CGPoint(x: 0.194, y: 0.376),
                    CGPoint(x: 0.166, y: 0.378),
                    CGPoint(x: 0.124, y: 0.466),
                    CGPoint(x: 0.142, y: 0.474),
                    CGPoint(x: 0.178, y: 0.422)
                ]
            ])

        case (.back, .glutes):
            return bilateralAll([
                // Средняя ягодичная (верхняя полка)
                [
                    CGPoint(x: 0.486, y: 0.448),
                    CGPoint(x: 0.332, y: 0.440),
                    CGPoint(x: 0.296, y: 0.478),
                    CGPoint(x: 0.428, y: 0.482)
                ],
                // Большая ягодичная
                [
                    CGPoint(x: 0.486, y: 0.486),
                    CGPoint(x: 0.312, y: 0.482),
                    CGPoint(x: 0.278, y: 0.532),
                    CGPoint(x: 0.322, y: 0.570),
                    CGPoint(x: 0.446, y: 0.562),
                    CGPoint(x: 0.486, y: 0.532)
                ]
            ])

        case (.back, .hamstrings):
            return bilateralAll([
                // Бицепс бедра (внешняя колонка)
                [
                    CGPoint(x: 0.372, y: 0.576),
                    CGPoint(x: 0.302, y: 0.576),
                    CGPoint(x: 0.282, y: 0.652),
                    CGPoint(x: 0.318, y: 0.716),
                    CGPoint(x: 0.366, y: 0.708)
                ],
                // Полусухожильная (внутренняя колонка)
                [
                    CGPoint(x: 0.448, y: 0.574),
                    CGPoint(x: 0.382, y: 0.578),
                    CGPoint(x: 0.378, y: 0.708),
                    CGPoint(x: 0.422, y: 0.716),
                    CGPoint(x: 0.446, y: 0.646)
                ]
            ])

        case (.back, .calves):
            return bilateralAll([
                // Латеральная икроножная головка
                [
                    CGPoint(x: 0.342, y: 0.742),
                    CGPoint(x: 0.296, y: 0.752),
                    CGPoint(x: 0.282, y: 0.818),
                    CGPoint(x: 0.324, y: 0.876),
                    CGPoint(x: 0.346, y: 0.838)
                ],
                // Медиальная икроножная головка
                [
                    CGPoint(x: 0.408, y: 0.746),
                    CGPoint(x: 0.352, y: 0.744),
                    CGPoint(x: 0.354, y: 0.842),
                    CGPoint(x: 0.372, y: 0.878),
                    CGPoint(x: 0.410, y: 0.808)
                ]
            ])

        default:
            return []
        }
    }

    /// Плавный замкнутый контур по средним точкам — органичные формы мышц вместо острых углов.
    private func smoothRoundedPolygon(_ points: [CGPoint], in size: CGSize) -> Path {
        guard points.count >= 3 else { return Path() }
        let scaled = points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        var path = Path()
        let firstMid = CGPoint(
            x: (scaled[scaled.count - 1].x + scaled[0].x) / 2,
            y: (scaled[scaled.count - 1].y + scaled[0].y) / 2
        )
        path.move(to: firstMid)
        for i in 0..<scaled.count {
            let current = scaled[i]
            let next = scaled[(i + 1) % scaled.count]
            let mid = CGPoint(x: (current.x + next.x) / 2, y: (current.y + next.y) / 2)
            path.addQuadCurve(to: mid, control: current)
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Детальный экран восстановления и готовности дня

struct BodyRecoverySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile
    var onChanged: (() -> Void)? = nil
    var onStartFreshWorkout: ((WorkoutTemplate) -> Void)? = nil

    @State private var selected: BodyRegion = .chest
    @State private var checkin: ReadinessMood? = ReadinessMood.today()

    private var snapshot: BodyRecoverySnapshot {
        MuscleRecoveryEngine.snapshot(for: profile, checkinOverride: .some(checkin))
    }

    var body: some View {
        let snap = snapshot
        ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    readinessHero(snap)
                    bodyCard(snap)
                    if let onStartFreshWorkout {
                        freshWorkoutActionCard(snap, onStart: onStartFreshWorkout)
                    }
                    inspectorCard(snap.state(for: selected))
                    ProgressMuscleDetails(profile: profile)
                    allMusclesList(snap)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Карта тела"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .tint(Theme.accent)
            .onAppear {
                if let top = snap.mostFatigued.first?.region ?? snap.todayPrimary.first {
                    selected = top
                }
            }
        }
    }

    private func readinessHero(_ snap: BodyRecoverySnapshot) -> some View {
        let ringColor: Color = snap.readinessScore >= 82 ? Theme.success : (snap.readinessScore >= 60 ? Theme.warning : Theme.accent)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(Color.ink.opacity(0.10), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: CGFloat(snap.readinessScore) / 100.0)
                        .stroke(ringColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(Motion.maybe(Motion.smooth, reduce: reduceMotion), value: snap.readinessScore)
                    VStack(spacing: 0) {
                        Text("\(snap.readinessScore)")
                            .font(.strain(size: 24, weight: .black, design: Theme.fontDesign))
                            .monospacedDigit()
                            .foregroundStyle(.ink)
                            .contentTransition(.numericText())
                        Text(L("ИЗ 100"))
                            .font(.strain(size: 8.5, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(Color.ink.opacity(0.5))
                    }
                }
                .frame(width: 78, height: 78)

                VStack(alignment: .leading, spacing: 5) {
                    Text(L("ГОТОВНОСТЬ ДНЯ"))
                        .font(.strain(size: 11, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(ringColor)
                    Text(L(snap.readinessLabel))
                        .font(.strain(size: 19, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    Text(L("Восстановлено групп: \(snap.readyCount) из \(BodyRegion.allCases.count)"))
                        .font(.strain(size: 12.5))
                        .foregroundStyle(Color.ink.opacity(0.58))
                }
                Spacer(minLength: 0)
            }

            Divider().overlay(Color.ink.opacity(0.08))

            VStack(alignment: .leading, spacing: 8) {
                Text(L("Как самочувствие сегодня?"))
                    .font(.strain(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.65))
                HStack(spacing: 8) {
                    ForEach(ReadinessMood.allCases) { mood in
                        let active = checkin == mood
                        Button {
                            UISelectionFeedbackGenerator().selectionChanged()
                            let next: ReadinessMood? = active ? nil : mood
                            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                                checkin = next
                            }
                            ReadinessMood.saveToday(next)
                            onChanged?()
                        } label: {
                            VStack(spacing: 3) {
                                Text(mood.emoji)
                                    .font(.strain(size: 19))
                                Text(L(mood.title))
                                    .font(.strain(size: 10.5, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? Color.white : Color.ink.opacity(0.75))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                active ? Theme.accent : Color.ink.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func bodyCard(_ snap: BodyRecoverySnapshot) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                VStack(spacing: 6) {
                    AnatomicalBodyView(
                        side: .front,
                        mode: .recovery(snap, selected: selected),
                        onSelect: { region in
                            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { selected = region }
                        }
                    )
                    .frame(height: 268)
                    Text(L("СПЕРЕДИ"))
                        .font(.strain(size: 10, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Color.ink.opacity(0.45))
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 6) {
                    AnatomicalBodyView(
                        side: .back,
                        mode: .recovery(snap, selected: selected),
                        onSelect: { region in
                            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { selected = region }
                        }
                    )
                    .frame(height: 268)
                    Text(L("СЗАДИ"))
                        .font(.strain(size: 10, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Color.ink.opacity(0.45))
                }
                .frame(maxWidth: .infinity)
            }

            HStack(spacing: 14) {
                legendDot(Theme.accent, label: L("Нагрузка"))
                legendDot(Theme.warning, label: L("Восстановление"))
                legendDot(Theme.success.opacity(0.65), label: L("Готова"))
            }
            .font(.strain(size: 11, weight: .medium))
            .foregroundStyle(Color.ink.opacity(0.62))
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func legendDot(_ color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }

    private func freshWorkoutActionCard(_ snap: BodyRecoverySnapshot, onStart: @escaping (WorkoutTemplate) -> Void) -> some View {
        let summary = MuscleRecoveryEngine.freshSummary(in: snap, limit: 3)
        return Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            let template = MuscleRecoveryEngine.freshWorkoutTemplate(for: profile, snapshot: snap)
            dismiss()
            onStart(template)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Собрать тренировку на свежие"))
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    Text(summary)
                        .font(.strain(size: 12))
                        .foregroundStyle(Theme.success)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.38))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    private func inspectorCard(_ state: MuscleRecoveryState) -> some View {
        let color: Color = state.recoveryPercent < 55 ? Theme.accent : (state.recoveryPercent < 85 ? Theme.warning : Theme.success)
        let targetMax = Double(state.region.optimalWeeklyRange.upperBound)
        let progress = min(1.0, state.weeklySets / max(1, targetMax))
        let lastLabel: String = {
            guard let hours = state.hoursSinceLastWork else { return L("За последние 7 дней не нагружалась") }
            if hours < 24 { return L("Последняя нагрузка: \(max(1, Int(hours.rounded()))) ч назад") }
            let days = max(1, Int((hours / 24.0).rounded()))
            return L("Последняя нагрузка: \(days) \(RuPlural.word(days, "день", "дня", "дней")) назад")
        }()

        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(state.region.title))
                        .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    Text(lastLabel)
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.56))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(state.recoveryPercent)%")
                        .font(.strain(size: 22, weight: .black, design: Theme.fontDesign))
                        .monospacedDigit()
                        .foregroundStyle(color)
                    Text(L(state.statusTitle))
                        .font(.strain(size: 10.5, weight: .bold))
                        .foregroundStyle(color)
                }
            }

            if state.inTodayPlan {
                Label(L("В ближайшей запланированной тренировке"), systemImage: "bolt.fill")
                    .font(.strain(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.accent.opacity(0.12), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(L("Объём за 7 дней"))
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.65))
                    Spacer()
                    Text("\(state.weeklySetsRounded) / \(state.region.optimalWeeklyRange.lowerBound)–\(state.region.optimalWeeklyRange.upperBound) \(L("подх."))")
                        .font(.strain(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(.ink)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.ink.opacity(0.08))
                        Capsule().fill(color)
                            .frame(width: max(progress > 0 ? 8 : 0, geo.size.width * progress))
                    }
                }
                .frame(height: 7)
            }

            if state.weeklySets < Double(state.region.optimalWeeklyRange.lowerBound),
               !state.inTodayPlan, !profile.completionLog.isEmpty {
                Text(L("Мало нагрузки. Если это приоритет, добавь упражнение."))
                    .font(.strain(size: 12)).foregroundStyle(.secondary)
            }
            if !state.recentExercises.isEmpty {
                Text(L("Недавно: ") + state.recentExercises.joined(separator: ", "))
                    .font(.strain(size: 12))
                    .foregroundStyle(Color.ink.opacity(0.6))
                    .lineLimit(2)
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func allMusclesList(_ snap: BodyRecoverySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("ВСЕ ГРУППЫ МЫШЦ"))
                .font(.strain(size: 11.5, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(Color.ink.opacity(0.45))
                .padding(.leading, 4)

            VStack(spacing: 0) {
                let items = snap.orderedStates
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let isSelected = selected == item.region
                    let color: Color = item.recoveryPercent < 55 ? Theme.accent : (item.recoveryPercent < 85 ? Theme.warning : Theme.success)
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { selected = item.region }
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(color)
                                .frame(width: 9, height: 9)
                            Text(L(item.region.title))
                                .font(.strain(size: 14.5, weight: isSelected ? .bold : .semibold))
                                .foregroundStyle(.ink)
                            Spacer()
                            Text("\(item.weeklySetsRounded) \(L("подх."))")
                                .font(.strain(size: 12).monospacedDigit())
                                .foregroundStyle(Color.ink.opacity(0.45))
                            Text("\(item.recoveryPercent)%")
                                .font(.strain(size: 14, weight: .bold).monospacedDigit())
                                .foregroundStyle(color)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(isSelected ? Theme.accent.opacity(0.08) : Color.clear)
                    }
                    .buttonStyle(.plain)

                    if index < items.count - 1 {
                        Divider().padding(.leading, 35).opacity(0.4)
                    }
                }
            }
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

// MARK: - Компактная плоская карточка карты тела

struct BodyRecoveryPreviewCard: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let snapshot: BodyRecoverySnapshot
    let onOpen: () -> Void
    var onMoodChanged: () -> Void = {}

    private var highlights: [MuscleRecoveryState] {
        let fatigued = snapshot.mostFatigued
        if !fatigued.isEmpty { return fatigued }
        let today = snapshot.todayPrimary.prefix(3).map { snapshot.state(for: $0) }
        if !today.isEmpty { return Array(today) }
        return Array(snapshot.orderedStates.prefix(3))
    }

    var body: some View {
        let readyColor: Color = snapshot.readinessScore >= 82 ? Theme.success : (snapshot.readinessScore >= 60 ? Theme.warning : Theme.accent)
        VStack(spacing: 10) {
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onOpen()
            }) {
                HStack(spacing: 12) {
                    HStack(spacing: 3) {
                        AnatomicalBodyView(side: .front, mode: .recovery(snapshot, selected: nil), glowIntensity: 0)
                            .frame(height: 84)
                        AnatomicalBodyView(side: .back, mode: .recovery(snapshot, selected: nil), glowIntensity: 0)
                            .frame(height: 84)
                    }
                    .allowsHitTesting(false)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(L("Восстановление мышц"))
                                .font(.strain(size: 10, weight: .bold))
                                .tracking(1.0)
                                .foregroundStyle(Theme.accent)
                            Spacer(minLength: 4)
                            Text("\(snapshot.readinessScore)%")
                                .font(.strain(size: 11, weight: .black).monospacedDigit())
                                .foregroundStyle(readyColor)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(readyColor.opacity(0.14), in: Capsule())
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color.ink.opacity(0.38))
                        }

                        VStack(spacing: 5) {
                            ForEach(highlights.prefix(3)) { item in
                                let color: Color = item.recoveryPercent < 55 ? Theme.accent : (item.recoveryPercent < 85 ? Theme.warning : Theme.success)
                                VStack(alignment: .leading, spacing: 2.5) {
                                    HStack {
                                        Text(L(item.region.title))
                                            .font(.strain(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.ink)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(item.recoveryPercent)%")
                                            .font(.strain(size: 10.5, weight: .bold).monospacedDigit())
                                            .foregroundStyle(color)
                                    }
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.ink.opacity(0.08))
                                            Capsule().fill(color)
                                                .frame(width: geo.size.width * CGFloat(item.recoveryPercent) / 100.0)
                                        }
                                    }
                                    .frame(height: 4)
                                }
                            }
                        }
                    }
                }
            }
            .buttonStyle(.pressable)

            HStack(spacing: 6) {
                Text(L("Самочувствие:"))
                    .font(.strain(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.5))
                Spacer(minLength: 2)
                ForEach(ReadinessMood.allCases) { mood in
                    let active = snapshot.checkin == mood
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        let next: ReadinessMood? = active ? nil : mood
                        ReadinessMood.saveToday(next)
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                            onMoodChanged()
                        }
                    } label: {
                        Text(mood.emoji)
                            .font(.strain(size: 14))
                            .frame(width: 34, height: 26)
                            .background(
                                active ? Theme.accent : Color.ink.opacity(0.07),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L(mood.title))
                }
            }
        }
        .padding(12)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
