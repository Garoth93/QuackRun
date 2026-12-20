import SwiftUI
import QuackCore

/// Vector drawing of the duck (species "duck"): flat, clean cartoon on the
/// 200×200 canvas. Layers: shadow, body, garments, head, face, accessories.
struct DuckArt: CreatureArt {

    // MARK: Palette

    enum C {
        static let body = Color(hex: "#FFD23F")
        static let shade = Color(hex: "#F4B400")
        static let belly = Color(hex: "#FFE680")
        static let beak = Color(hex: "#FF8C1A")
        static let beakDark = Color(hex: "#D9480F")
        static let eye = Color(hex: "#2B1D14")
        static let cheek = Color(hex: "#FF9AA2")
        static let egg = Color(hex: "#FFF4DC")
        static let eggShade = Color(hex: "#F0DDB8")
        static let speckle = Color(hex: "#E9C98F")
        static let feet = Color(hex: "#FF9F1C")
        static let tear = Color(hex: "#5BC0EB")
        static let gold = Color(hex: "#FFC94D")
        static let goldDark = Color(hex: "#E0A100")
        static let red = Color(hex: "#E63946")
        static let raincoat = Color(hex: "#FFC300")
        static let raincoatDark = Color(hex: "#D99A00")
        static let shirt = Color(hex: "#3A86FF")
        static let shirtDark = Color(hex: "#2667CC")
    }

    // MARK: Geometry per level

    struct Geo {
        var headC: CGPoint
        var headR: CGFloat
        var bodyC: CGPoint
        var bodyW: CGFloat
        var bodyH: CGFloat
        var feetY: CGFloat
        var isEgg = false
        var tuft = false
        var neck = false
        var headband = false

        var headColor: Color { isEgg ? C.egg : C.body }
        var leftEye: CGPoint { CGPoint(x: headC.x - headR * 0.38, y: headC.y - headR * 0.12) }
        var rightEye: CGPoint { CGPoint(x: headC.x + headR * 0.38, y: headC.y - headR * 0.12) }
        var eyeW: CGFloat { headR * 0.26 }
        var eyeH: CGFloat { headR * 0.34 }
        var beakC: CGPoint { CGPoint(x: headC.x, y: headC.y + headR * 0.32) }
        var neckPoint: CGPoint { CGPoint(x: headC.x, y: isEgg ? bodyC.y + bodyH * 0.12 : headC.y + headR * 0.92) }
        var chest: CGPoint { CGPoint(x: bodyC.x, y: isEgg ? bodyC.y + bodyH * 0.3 : bodyC.y - bodyH * 0.05) }
    }

    static func geo(_ level: Int) -> Geo {
        switch level {
        case ..<1:
            return Geo(headC: CGPoint(x: 100, y: 108), headR: 40, bodyC: CGPoint(x: 100, y: 116), bodyW: 108, bodyH: 132, feetY: 182, isEgg: true)
        case 1:
            return Geo(headC: CGPoint(x: 100, y: 94), headR: 36, bodyC: CGPoint(x: 100, y: 146), bodyW: 96, bodyH: 66, feetY: 180, tuft: true)
        case 2:
            return Geo(headC: CGPoint(x: 100, y: 80), headR: 38, bodyC: CGPoint(x: 100, y: 140), bodyW: 124, bodyH: 84, feetY: 184, tuft: true)
        case 3:
            return Geo(headC: CGPoint(x: 100, y: 64), headR: 35, bodyC: CGPoint(x: 100, y: 138), bodyW: 140, bodyH: 96, feetY: 188, neck: true)
        default:
            return Geo(headC: CGPoint(x: 100, y: 64), headR: 35, bodyC: CGPoint(x: 100, y: 138), bodyW: 140, bodyH: 96, feetY: 188, neck: true, headband: true)
        }
    }

    func faceRect(level: Int) -> CGRect {
        let g = Self.geo(level)
        let r = g.headR * 1.45
        return CGRect(x: g.headC.x - r, y: g.headC.y - r, width: r * 2, height: r * 2)
    }

    // MARK: Layers

    func layers(_ pose: CreaturePose) -> [ArtLayer] {
        let g = Self.geo(pose.level)
        var out: [ArtLayer] = [
            ArtLayer("shadow", z: 0) { ell(Color.black.opacity(0.12), CGPoint(x: 100, y: g.feetY + 6), g.bodyW * 0.95, 14) },
            ArtLayer("body", z: 10) { body(g) },
            ArtLayer("head", z: 14) { head(g) },
            ArtLayer("face", z: 20) { face(g, pose) }
        ]
        for a in pose.accessories {
            switch a {
            case "ski": out.append(ArtLayer(a, z: 11) { skis(g) })
            case "raceShirt": out.append(ArtLayer(a, z: 12) { garment(g, color: C.shirt, dark: C.shirtDark, bib: true) })
            case "raincoat":
                out.append(ArtLayer(a, z: 12) { garment(g, color: C.raincoat, dark: C.raincoatDark, bib: false) })
                out.append(ArtLayer("\(a)-hat", z: 30) { rainHat(g) })
            case "scarf": out.append(ArtLayer(a, z: 16) { scarf(g) })
            case "medal": out.append(ArtLayer(a, z: 18) { medal(g) })
            case "sunglasses": out.append(ArtLayer(a, z: 26) { sunglasses(g) })
            default: break
            }
        }
        return out
    }

    // MARK: Base

    @ViewBuilder
    private func body(_ g: Geo) -> some View {
        ZStack {
            if g.isEgg {
                ell(C.egg, g.bodyC, g.bodyW, g.bodyH)
                ell(C.eggShade, CGPoint(x: g.bodyC.x + 18, y: g.bodyC.y + 30), g.bodyW * 0.6, g.bodyH * 0.55, rot: -15)
                    .mask(Ellipse().frame(width: g.bodyW, height: g.bodyH).position(g.bodyC))
                ell(Color.white.opacity(0.7), CGPoint(x: 72, y: 80), 18, 30, rot: -20)
                ell(C.speckle, CGPoint(x: 128, y: 92), 9, 7)
                ell(C.speckle, CGPoint(x: 70, y: 150), 8, 6)
                ell(C.speckle, CGPoint(x: 134, y: 140), 6, 5)
                ell(C.speckle, CGPoint(x: 112, y: 64), 6, 5)
                // Crack on top.
                Path { p in
                    p.move(to: CGPoint(x: 70, y: 74))
                    p.addLine(to: CGPoint(x: 82, y: 66))
                    p.addLine(to: CGPoint(x: 92, y: 76))
                    p.addLine(to: CGPoint(x: 104, y: 64))
                    p.addLine(to: CGPoint(x: 116, y: 75))
                    p.addLine(to: CGPoint(x: 128, y: 68))
                }
                .stroke(C.speckle, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            } else {
                // Feet.
                ell(C.feet, CGPoint(x: g.bodyC.x - g.bodyW * 0.2, y: g.feetY), g.bodyW * 0.24, 11)
                ell(C.feet, CGPoint(x: g.bodyC.x + g.bodyW * 0.2, y: g.feetY), g.bodyW * 0.24, 11)
                // Body, belly, wings.
                ell(C.body, g.bodyC, g.bodyW, g.bodyH)
                ell(C.belly, CGPoint(x: g.bodyC.x, y: g.bodyC.y + g.bodyH * 0.12), g.bodyW * 0.58, g.bodyH * 0.6)
                ell(C.shade, CGPoint(x: g.bodyC.x - g.bodyW * 0.44, y: g.bodyC.y + 2), g.bodyW * 0.24, g.bodyH * 0.56, rot: 22)
                ell(C.shade, CGPoint(x: g.bodyC.x + g.bodyW * 0.44, y: g.bodyC.y + 2), g.bodyW * 0.24, g.bodyH * 0.56, rot: -22)
            }
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    @ViewBuilder
    private func head(_ g: Geo) -> some View {
        ZStack {
            if !g.isEgg {
                if g.neck {
                    Capsule().fill(C.body)
                        .frame(width: g.headR * 1.15, height: (g.bodyC.y - g.headC.y))
                        .position(x: g.headC.x, y: (g.headC.y + g.bodyC.y) / 2 - 6)
                }
                if g.tuft {
                    ell(C.shade, CGPoint(x: g.headC.x - 6, y: g.headC.y - g.headR - 4), 10, 20, rot: -25)
                    ell(C.body, CGPoint(x: g.headC.x + 2, y: g.headC.y - g.headR - 7), 10, 22, rot: 8)
                    ell(C.shade, CGPoint(x: g.headC.x + 10, y: g.headC.y - g.headR - 2), 8, 16, rot: 35)
                }
                Circle().fill(C.body).frame(width: g.headR * 2, height: g.headR * 2).position(g.headC)
                ell(Color.white.opacity(0.35), CGPoint(x: g.headC.x - g.headR * 0.45, y: g.headC.y - g.headR * 0.55), g.headR * 0.42, g.headR * 0.26, rot: -30)
                if g.headband {
                    Capsule().fill(C.red)
                        .frame(width: g.headR * 2.02, height: g.headR * 0.34)
                        .position(x: g.headC.x, y: g.headC.y - g.headR * 0.58)
                        .mask(Circle().frame(width: g.headR * 2, height: g.headR * 2).position(g.headC))
                    Rectangle().fill(Color.white)
                        .frame(width: g.headR * 2, height: g.headR * 0.07)
                        .position(x: g.headC.x, y: g.headC.y - g.headR * 0.58)
                        .mask(Circle().frame(width: g.headR * 2, height: g.headR * 2).position(g.headC))
                    ell(C.red, CGPoint(x: g.headC.x + g.headR * 1.06, y: g.headC.y - g.headR * 0.48), 16, 7, rot: 25)
                    ell(C.red, CGPoint(x: g.headC.x + g.headR * 1.08, y: g.headC.y - g.headR * 0.68), 16, 7, rot: -20)
                }
            }
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    // MARK: Face (mood)

    @ViewBuilder
    private func face(_ g: Geo, _ pose: CreaturePose) -> some View {
        let mood = pose.mood
        ZStack {
            // Cheeks.
            if mood >= .happy {
                ell(C.cheek.opacity(0.8), CGPoint(x: g.headC.x - g.headR * 0.62, y: g.headC.y + g.headR * 0.22), g.headR * 0.3, g.headR * 0.18)
                ell(C.cheek.opacity(0.8), CGPoint(x: g.headC.x + g.headR * 0.62, y: g.headC.y + g.headR * 0.22), g.headR * 0.3, g.headR * 0.18)
            }
            eyes(g, pose)
            beak(g, mood: mood, eating: pose.eating)
            if mood == .sad {
                // Tear.
                Path { p in
                    let c = CGPoint(x: g.leftEye.x - 2, y: g.leftEye.y + g.eyeH * 0.9)
                    p.move(to: CGPoint(x: c.x, y: c.y - 7))
                    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + 6), control: CGPoint(x: c.x + 8, y: c.y + 4))
                    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - 7), control: CGPoint(x: c.x - 8, y: c.y + 4))
                }
                .fill(C.tear)
            }
            if mood == .hungry && !pose.eating {
                // Drool and tummy rumble.
                ell(C.tear, CGPoint(x: g.beakC.x + g.headR * 0.3, y: g.beakC.y + g.headR * 0.38), 5, 8)
                if !g.isEgg {
                    rumble(CGPoint(x: g.bodyC.x + g.bodyW * 0.56, y: g.bodyC.y + 4))
                }
            }
            if mood == .ecstatic {
                sparkle(CGPoint(x: g.headC.x - g.headR * 1.25, y: g.headC.y - g.headR * 0.7), 9)
                sparkle(CGPoint(x: g.headC.x + g.headR * 1.3, y: g.headC.y - g.headR * 0.2), 7)
                sparkle(CGPoint(x: g.headC.x + g.headR * 0.95, y: g.headC.y - g.headR * 1.25), 6)
            }
            if pose.eating {
                ell(Color(hex: "#C68B59"), CGPoint(x: g.beakC.x - 14, y: g.beakC.y + g.headR * 0.55), 5, 4)
                ell(Color(hex: "#C68B59"), CGPoint(x: g.beakC.x + 12, y: g.beakC.y + g.headR * 0.6), 4, 3)
                ell(Color(hex: "#C68B59"), CGPoint(x: g.beakC.x + 2, y: g.beakC.y + g.headR * 0.75), 4, 4)
            }
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    @ViewBuilder
    private func eyes(_ g: Geo, _ pose: CreaturePose) -> some View {
        let closedHappy = pose.mood == .ecstatic || pose.eating
        ForEach([g.leftEye, g.rightEye], id: \.x) { e in
            if pose.blink || closedHappy {
                Path { p in
                    if closedHappy {
                        // ^ ^
                        p.move(to: CGPoint(x: e.x - g.eyeW * 0.7, y: e.y + 3))
                        p.addQuadCurve(to: CGPoint(x: e.x + g.eyeW * 0.7, y: e.y + 3), control: CGPoint(x: e.x, y: e.y - g.eyeH * 0.7))
                    } else {
                        p.move(to: CGPoint(x: e.x - g.eyeW * 0.6, y: e.y + 2))
                        p.addQuadCurve(to: CGPoint(x: e.x + g.eyeW * 0.6, y: e.y + 2), control: CGPoint(x: e.x, y: e.y + 5))
                    }
                }
                .stroke(C.eye, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            } else {
                let small: CGFloat = pose.mood == .sad ? 0.85 : 1
                ell(C.eye, e, g.eyeW * small, g.eyeH * small)
                Circle().fill(.white).frame(width: g.eyeW * 0.38, height: g.eyeW * 0.38)
                    .position(x: e.x + g.eyeW * 0.15, y: e.y - g.eyeH * 0.2)
                if pose.mood == .hungry {
                    // Heavy lids.
                    Rectangle().fill(g.headColor)
                        .frame(width: g.eyeW * 1.6, height: g.eyeH * 0.55)
                        .position(x: e.x, y: e.y - g.eyeH * 0.32)
                }
                if pose.mood == .sad {
                    let inner: CGFloat = e.x < g.headC.x ? 1 : -1
                    Path { p in
                        p.move(to: CGPoint(x: e.x - inner * g.eyeW * 0.9, y: e.y - g.eyeH * 0.75))
                        p.addLine(to: CGPoint(x: e.x + inner * g.eyeW * 0.6, y: e.y - g.eyeH * 1.05))
                    }
                    .stroke(C.eye, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                }
            }
        }
    }

    @ViewBuilder
    private func beak(_ g: Geo, mood: Mood, eating: Bool) -> some View {
        let w = g.headR * (g.isEgg ? 0.6 : 0.9)
        let h = g.headR * (g.isEgg ? 0.26 : 0.36)
        let c = CGPoint(x: g.beakC.x, y: g.beakC.y + (mood == .sad ? 3 : 0))
        let open: CGFloat = eating ? 0.9 : (mood == .ecstatic ? 0.85 : mood == .happy ? 0.55 : mood == .hungry ? 0.7 : 0)
        if open > 0 {
            // Lower beak / open mouth.
            ell(C.beakDark, CGPoint(x: c.x, y: c.y + h * 0.55), w * (mood == .hungry ? 0.5 : 0.72), h * (0.6 + open))
        }
        ell(C.beak, c, w, h)
        ell(Color.white.opacity(0.35), CGPoint(x: c.x - w * 0.18, y: c.y - h * 0.18), w * 0.3, h * 0.25)
        if open == 0 {
            Path { p in
                p.move(to: CGPoint(x: c.x - w * 0.35, y: c.y + h * 0.42))
                p.addQuadCurve(to: CGPoint(x: c.x + w * 0.35, y: c.y + h * 0.42),
                               control: CGPoint(x: c.x, y: c.y + h * (mood == .sad ? 0.2 : 0.7)))
            }
            .stroke(C.beakDark, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    // MARK: Accessories

    /// Clothes: the body shape in the garment colour, lower part only.
    @ViewBuilder
    private func garment(_ g: Geo, color: Color, dark: Color, bib: Bool) -> some View {
        let top = g.isEgg ? g.bodyC.y + g.bodyH * 0.02 : g.bodyC.y - g.bodyH * 0.34
        let w = g.bodyW + (g.isEgg ? 2 : 6)
        let h = g.bodyH + (g.isEgg ? 2 : 6)
        ZStack {
            ell(color, g.bodyC, w, h)
            ell(dark.opacity(0.35), CGPoint(x: g.bodyC.x - g.bodyW * 0.44, y: g.bodyC.y + 4), g.bodyW * 0.22, g.bodyH * 0.5, rot: 22)
            ell(dark.opacity(0.35), CGPoint(x: g.bodyC.x + g.bodyW * 0.44, y: g.bodyC.y + 4), g.bodyW * 0.22, g.bodyH * 0.5, rot: -22)
            if bib {
                RoundedRectangle(cornerRadius: 3).fill(.white)
                    .frame(width: g.bodyW * 0.36, height: g.bodyH * 0.26)
                    .position(x: g.bodyC.x, y: g.bodyC.y + g.bodyH * 0.12)
                Text("42").font(.system(size: max(8, g.bodyH * 0.17), weight: .heavy, design: .rounded))
                    .foregroundStyle(dark)
                    .position(x: g.bodyC.x, y: g.bodyC.y + g.bodyH * 0.12)
            } else {
                Rectangle().fill(dark).frame(width: 2.5, height: g.bodyH * 0.5).position(x: g.bodyC.x, y: g.bodyC.y + g.bodyH * 0.12)
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(dark).frame(width: 6, height: 6)
                        .position(x: g.bodyC.x + 7, y: g.bodyC.y - g.bodyH * 0.05 + CGFloat(i) * g.bodyH * 0.16)
                }
            }
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
        .mask(Rectangle().frame(width: CreatureCanvas.size, height: CreatureCanvas.size - top).position(x: 100, y: top + (CreatureCanvas.size - top) / 2))
    }

    @ViewBuilder
    private func rainHat(_ g: Geo) -> some View {
        let top = g.isEgg ? CGPoint(x: g.bodyC.x, y: g.bodyC.y - g.bodyH * 0.42) : CGPoint(x: g.headC.x, y: g.headC.y - g.headR * 0.62)
        let r = g.isEgg ? g.bodyW * 0.42 : g.headR
        ZStack {
            // Crown: upper half of an ellipse.
            ell(C.raincoat, CGPoint(x: top.x, y: top.y + 2), r * 1.56, r * 1.5)
                .mask(Rectangle().frame(width: CreatureCanvas.size, height: top.y + 2).position(x: 100, y: (top.y + 2) / 2))
            ell(C.raincoatDark, CGPoint(x: top.x, y: top.y + 4), r * 2.5, r * 0.36)
            ell(C.raincoat, CGPoint(x: top.x, y: top.y + 1), r * 2.4, r * 0.3)
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    @ViewBuilder
    private func sunglasses(_ g: Geo) -> some View {
        let w = g.headR * 0.56, h = g.headR * 0.4
        ZStack {
            Capsule().fill(Color(hex: "#1B1B1B")).frame(width: g.rightEye.x - g.leftEye.x, height: 3).position(x: g.headC.x, y: g.leftEye.y - 3)
            ForEach([g.leftEye, g.rightEye], id: \.x) { e in
                RoundedRectangle(cornerRadius: h * 0.45).fill(Color(hex: "#1B1B1B")).frame(width: w, height: h).position(e)
                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.45)).frame(width: w * 0.35, height: 3)
                    .rotationEffect(.degrees(-20)).position(x: e.x - w * 0.12, y: e.y - h * 0.15)
            }
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    @ViewBuilder
    private func scarf(_ g: Geo) -> some View {
        let n = g.neckPoint
        let w = g.isEgg ? g.bodyW * 0.98 : g.headR * 1.9
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(C.red).frame(width: w, height: 15).position(n)
            RoundedRectangle(cornerRadius: 5).fill(C.red).frame(width: 13, height: 34)
                .rotationEffect(.degrees(-12)).position(x: n.x + w * 0.28, y: n.y + 18)
            ForEach(0..<3, id: \.self) { i in
                Rectangle().fill(Color.white.opacity(0.8)).frame(width: 3, height: 15)
                    .position(x: n.x - w * 0.3 + CGFloat(i) * w * 0.22, y: n.y)
            }
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    @ViewBuilder
    private func medal(_ g: Geo) -> some View {
        let c = g.chest
        let n = g.neckPoint
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: n.x - 14, y: n.y))
                p.addLine(to: CGPoint(x: c.x - 3, y: c.y - 10))
                p.addLine(to: CGPoint(x: c.x + 3, y: c.y - 10))
                p.addLine(to: CGPoint(x: n.x + 14, y: n.y))
                p.addLine(to: CGPoint(x: n.x + 7, y: n.y))
                p.addLine(to: CGPoint(x: c.x, y: c.y - 16))
                p.addLine(to: CGPoint(x: n.x - 7, y: n.y))
                p.closeSubpath()
            }
            .fill(C.red)
            Circle().fill(C.goldDark).frame(width: 26, height: 26).position(c)
            Circle().fill(C.gold).frame(width: 21, height: 21).position(c)
            Image(systemName: "star.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(C.goldDark).position(c)
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    @ViewBuilder
    private func skis(_ g: Geo) -> some View {
        let y = g.feetY + 7
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { s in
                Path { p in
                    let x0 = g.bodyC.x - 70, x1 = g.bodyC.x + 62
                    let yy = y + CGFloat(s) * 4
                    p.move(to: CGPoint(x: x0, y: yy))
                    p.addLine(to: CGPoint(x: x1, y: yy))
                    p.addQuadCurve(to: CGPoint(x: x1 + 12, y: yy - 10), control: CGPoint(x: x1 + 12, y: yy))
                }
                .stroke(s < 0 ? C.red : Color(hex: "#1D3557"), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            }
            // Poles.
            Path { p in
                p.move(to: CGPoint(x: g.bodyC.x - g.bodyW * 0.52, y: g.bodyC.y))
                p.addLine(to: CGPoint(x: g.bodyC.x - g.bodyW * 0.62, y: y + 4))
                p.move(to: CGPoint(x: g.bodyC.x + g.bodyW * 0.52, y: g.bodyC.y))
                p.addLine(to: CGPoint(x: g.bodyC.x + g.bodyW * 0.62, y: y + 4))
            }
            .stroke(Color(hex: "#6C757D"), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }

    // MARK: Helpers

    private func ell(_ color: Color, _ c: CGPoint, _ w: CGFloat, _ h: CGFloat, rot: Double = 0) -> some View {
        Ellipse().fill(color).frame(width: w, height: h).rotationEffect(.degrees(rot)).position(c)
    }

    private func sparkle(_ c: CGPoint, _ r: CGFloat) -> some View {
        Path { p in
            p.move(to: CGPoint(x: c.x, y: c.y - r))
            p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c)
        }
        .fill(C.gold)
    }

    private func rumble(_ c: CGPoint) -> some View {
        Path { p in
            for i in 0..<2 {
                let y = c.y + CGFloat(i) * 8
                p.move(to: CGPoint(x: c.x, y: y))
                p.addQuadCurve(to: CGPoint(x: c.x + 10, y: y), control: CGPoint(x: c.x + 5, y: y - 5))
            }
        }
        .stroke(C.shade, style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }
}
