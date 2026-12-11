import SwiftUI

struct SqueezeArcShape: Shape {
    let radius: CGFloat
    let startAngle: Angle
    let endAngle: Angle
    let bandThickness: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.maxY + radius * 0.25)
        var p = Path()
        p.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        return p.strokedPath(StrokeStyle(lineWidth: bandThickness, lineCap: .round, lineJoin: .round))
    }
}

struct SqueezeArcPaletteView: View {
    @Binding var toolMode: EditorToolMode
    @Binding var penStyle: PenStyle
    @Binding var penColorHex: String
    @Binding var highlighterColorHex: String
    let canUndo: Bool
    let canRedo: Bool
    let onUndo: () -> Void
    let onRedo: () -> Void
    let onClose: () -> Void

    @State private var showColorRing: Bool = false

    private let arcRadius: CGFloat = 158
    private let arcCenterYOffset: CGFloat = 158 * 0.25

    var body: some View {
        ZStack {
            // Curved frosted-glass arc background matching Apple Pencil Pro Squeeze palette
            SqueezeArcShape(
                radius: arcRadius,
                startAngle: .degrees(-144),
                endAngle: .degrees(-36),
                bandThickness: 60
            )
            .fill(.ultraThinMaterial)
            .overlay(
                SqueezeArcShape(
                    radius: arcRadius,
                    startAngle: .degrees(-144),
                    endAngle: .degrees(-36),
                    bandThickness: 60
                )
                .stroke(Color.primary.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 18, x: 0, y: 8)

            // Outer quick color dots when Color Wheel is tapped
            if showColorRing {
                let colors = (toolMode == .highlighter)
                    ? SubjectPalette.highlighterColors
                    : ["#1C1C1E", "#007AFF", "#FF3B30", "#34C759", "#AF52DE", "#FF9500"]
                ForEach(Array(colors.enumerated()), id: \.offset) { idx, hex in
                    let angleDeg = -126.0 + Double(idx) * (72.0 / Double(max(1, colors.count - 1)))
                    let pos = arcPoint(angleDeg: angleDeg, radiusOffset: 54)
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 26, height: 26)
                        .overlay(
                            Circle().strokeBorder(.white, lineWidth: 2)
                        )
                        .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
                        .position(pos)
                        .onTapGesture {
                            if toolMode == .highlighter {
                                highlighterColorHex = hex
                            } else {
                                penColorHex = hex
                                toolMode = .pen
                            }
                            onClose()
                        }
                }
            }

            // 1. Undo (-137 deg)
            arcButton(
                angleDeg: -137,
                isActive: false,
                disabled: !canUndo,
                action: onUndo
            ) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(canUndo ? .primary : .tertiary)
            }

            // 2. Redo (-122 deg)
            arcButton(
                angleDeg: -122,
                isActive: false,
                disabled: !canRedo,
                action: onRedo
            ) {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(canRedo ? .primary : .tertiary)
            }

            // 3. Eraser (-106 deg)
            let isEraser = (toolMode == .eraserObject || toolMode == .eraserPixel)
            arcButton(
                angleDeg: -106,
                isActive: isEraser,
                disabled: false
            ) {
                toolMode = .eraserObject
                onClose()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.pink.opacity(0.85))
                        .frame(width: 18, height: 22)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 18, height: 9)
                        .offset(y: 6)
                }
                .rotationEffect(.degrees(-14))
            }

            // 4. Main Pen (-90 deg — center!)
            let isPen = (toolMode == .pen)
            arcButton(
                angleDeg: -90,
                isActive: isPen,
                disabled: false
            ) {
                toolMode = .pen
                onClose()
            } label: {
                VStack(spacing: 0) {
                    TriangleTip()
                        .fill(Color(hex: penColorHex == "#FFFFFF" ? "#007AFF" : penColorHex))
                        .frame(width: 13, height: 14)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.primary.opacity(0.82))
                        .frame(width: 13, height: 18)
                }
            }

            // 5. Highlighter (-75 deg)
            let isHighlighter = (toolMode == .highlighter)
            arcButton(
                angleDeg: -75,
                isActive: isHighlighter,
                disabled: false
            ) {
                toolMode = .highlighter
                onClose()
            } label: {
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: highlighterColorHex))
                        .frame(width: 12, height: 9)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.secondary.opacity(0.45))
                        .frame(width: 14, height: 17)
                }
                .rotationEffect(.degrees(12))
            }

            // 6. Color Wheel (-61 deg)
            arcButton(
                angleDeg: -61,
                isActive: showColorRing,
                disabled: false
            ) {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                    showColorRing.toggle()
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            AngularGradient(
                                colors: [.red, .orange, .yellow, .green, .blue, .purple, .red],
                                center: .center
                            )
                        )
                        .frame(width: 28, height: 28)
                    Circle()
                        .fill(Color(hex: toolMode == .highlighter ? highlighterColorHex : penColorHex))
                        .frame(width: 12, height: 12)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                }
            }

            // 7. Image Copy Pen (-48 deg)
            arcButton(
                angleDeg: -48,
                isActive: toolMode == .copyImage,
                disabled: false
            ) {
                toolMode = .copyImage
                onClose()
            } label: {
                Image(systemName: "crop")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(toolMode == .copyImage ? .blue : .primary)
            }

            // 8. Ask AI Pen (-37 deg)
            arcButton(
                angleDeg: -37,
                isActive: toolMode == .snipAI,
                disabled: false
            ) {
                toolMode = .snipAI
                onClose()
            } label: {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(toolMode == .snipAI ? .white : .purple)
            }
        }
        .frame(width: 340, height: 210)
    }

    private func arcPoint(angleDeg: Double, radiusOffset: CGFloat = 0) -> CGPoint {
        let rad = Angle.degrees(angleDeg).radians
        let centerX: CGFloat = 170
        let centerY: CGFloat = 210 + arcCenterYOffset
        let r = arcRadius + radiusOffset
        return CGPoint(
            x: centerX + r * CGFloat(Foundation.cos(rad)),
            y: centerY + r * CGFloat(Foundation.sin(rad))
        )
    }

    private func arcButton<Content: View>(
        angleDeg: Double,
        isActive: Bool,
        disabled: Bool,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Content
    ) -> some View {
        let popOffset: CGFloat = isActive ? 14 : 0
        let pos = arcPoint(angleDeg: angleDeg, radiusOffset: popOffset)
        return Button(action: action) {
            label()
                .frame(width: 38, height: 38)
                .background(
                    Circle()
                        .fill(isActive ? Color(.systemBackground) : Color(.secondarySystemBackground).opacity(0.65))
                )
                .shadow(color: .black.opacity(isActive ? 0.18 : 0.06), radius: isActive ? 6 : 2, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .position(pos)
    }
}

private struct TriangleTip: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
