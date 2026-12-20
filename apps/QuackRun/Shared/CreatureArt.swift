import SwiftUI
import UIKit
import QuackCore

// MARK: - Art interface
//
// Drawings are separate from the logic: every species draws itself as layers
// on the same square canvas (200×200 points): base, face (mood), accessories.
// Vector art is SwiftUI shapes; a species can instead (or later) use
// transparent PNG/SVG images in `Art.xcassets` with the same canvas and
// these names (they win over the vector art when present):
//
//   <species>-L<level>-base          body of the level (required)
//   <species>-L<level>-<mood>        face (or <species>-<mood> for all levels)
//   <species>-L<level>-acc-<id>      accessory (or <species>-acc-<id>)
//
// moods: sad, hungry, calm, happy, ecstatic; accessory ids from the species.

struct CreaturePose: Equatable {
    var level: Int
    var mood: Mood
    var accessories: [String]
    var blink = false
    var eating = false
}

struct ArtLayer: Identifiable {
    let id: String
    let z: Double
    let view: AnyView

    init<V: View>(_ id: String, z: Double, @ViewBuilder _ content: () -> V) {
        self.id = id
        self.z = z
        self.view = AnyView(content())
    }
}

protocol CreatureArt {
    func layers(_ pose: CreaturePose) -> [ArtLayer]
    /// Part of the canvas with the face (lock screen widgets).
    func faceRect(level: Int) -> CGRect
}

enum CreatureCanvas {
    static let size: CGFloat = 200
    static var full: CGRect { CGRect(x: 0, y: 0, width: size, height: size) }
}

/// species id → drawing. A species without vector art uses its images.
enum CreatureArtRegistry {
    static let vector: [String: any CreatureArt] = [
        Species.duck.id: DuckArt()
    ]

    static func art(for speciesID: String) -> any CreatureArt {
        if ImageLayersArt.hasImages(speciesID) { return ImageLayersArt(speciesID: speciesID) }
        return vector[speciesID] ?? ImageLayersArt(speciesID: speciesID)
    }
}

/// Layers from images (PNG/SVG with transparency, same canvas).
struct ImageLayersArt: CreatureArt {
    let speciesID: String

    static func hasImages(_ id: String) -> Bool { UIImage(named: "\(id)-L0-base") != nil }

    private func image(_ names: [String]) -> UIImage? {
        for n in names { if let i = UIImage(named: n) { return i } }
        return nil
    }

    func layers(_ pose: CreaturePose) -> [ArtLayer] {
        let id = speciesID, l = pose.level
        var out: [ArtLayer] = []
        func add(_ key: String, _ z: Double, _ names: [String]) {
            if let img = image(names) {
                out.append(ArtLayer(key, z: z) {
                    Image(uiImage: img).resizable().scaledToFit().frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
                })
            }
        }
        add("base", 10, ["\(id)-L\(l)-base", "\(id)-base"])
        add("face", 20, ["\(id)-L\(l)-\(pose.mood.key)", "\(id)-\(pose.mood.key)"])
        for (i, a) in pose.accessories.enumerated() {
            add("acc-\(a)", 30 + Double(i), ["\(id)-L\(l)-acc-\(a)", "\(id)-acc-\(a)"])
        }
        if out.isEmpty {
            out.append(ArtLayer("placeholder", z: 0) { MysteryEgg() })
        }
        return out
    }

    func faceRect(level: Int) -> CGRect { CGRect(x: 30, y: 10, width: 140, height: 140) }
}

/// Draws a creature (or just its face) at the requested size.
struct CreatureView: View {
    let speciesID: String
    let pose: CreaturePose
    var size: CGFloat
    var faceOnly = false

    var body: some View {
        let art = CreatureArtRegistry.art(for: speciesID)
        let rect = faceOnly ? art.faceRect(level: pose.level) : CreatureCanvas.full
        let scale = size / max(rect.width, rect.height)
        let layers = art.layers(pose).sorted { $0.z < $1.z }
        ZStack(alignment: .topLeading) {
            ForEach(layers) { $0.view }
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
        .scaleEffect(scale, anchor: .topLeading)
        .offset(x: -rect.minX * scale + (size - rect.width * scale) / 2,
                y: -rect.minY * scale + (size - rect.height * scale) / 2)
        .frame(width: size, height: size, alignment: .topLeading)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Silhouette for species still to come (gallery).
struct MysteryEgg: View {
    var body: some View {
        ZStack {
            Ellipse().fill(Color.black.opacity(0.10)).frame(width: 110, height: 14).position(x: 100, y: 184)
            Ellipse().fill(Color(hex: "#B8B2A7")).frame(width: 108, height: 132).position(x: 100, y: 116)
            Ellipse().fill(Color.white.opacity(0.25)).frame(width: 30, height: 46).rotationEffect(.degrees(-20)).position(x: 76, y: 88)
            Text("?").font(.system(size: 64, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.9)).position(x: 100, y: 122)
        }
        .frame(width: CreatureCanvas.size, height: CreatureCanvas.size)
    }
}
