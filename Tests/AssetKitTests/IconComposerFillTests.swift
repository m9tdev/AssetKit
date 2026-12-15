import Foundation
import Testing
@testable import AssetKit

/// Background and dark-layer fill rules of Icon Composer icons, from
/// actool 27.0 oracles (the same for macosx and iphoneos).
@Suite("Icon Composer fills")
struct IconComposerFillTests {
    typealias C = IconComposerCompiler

    static func model(fill: Any?, layerFill: Any? = nil) throws -> C.IconModel {
        var layer: [String: Any] = ["image-name": "ring.svg", "name": "ring"]
        if let layerFill { layer["fill"] = layerFill }
        var json: [String: Any] = ["groups": [["layers": [layer]]]]
        if let fill { json["fill"] = fill }
        return try C.parseModel(json)
    }

    static let red = C.IconColor(colorSpaceID: 3, components: [0.9, 0.1, 0.1, 1])
    static let halfRed = C.IconColor(colorSpaceID: 3, components: [0.9, 0.1, 0.1, 0.5])
    static var ringGradient: [String: Any] { ["linear-gradient": [
        "display-p3:1.00000,1.00000,1.00000,1.00000", "display-p3:0.80000,0.90000,1.00000,1.00000"]] }

    @Test("No fill: white in light, system-dark in dark, white on dark layers")
    func noFill() throws {
        let m = try Self.model(fill: nil)
        #expect(C.backgroundFill(m, appearance: nil) == .solid(C.white))
        #expect(C.backgroundFill(m, appearance: .tinted) == .solid(C.white))
        #expect(C.backgroundFill(m, appearance: .dark) == C.presetFill("system-dark"))
        #expect(C.automaticDarkFill(m, layer: m.groups[0].layers[0], lightShape: true) == .solid(C.white))
        #expect(C.automaticDarkFill(m, layer: m.groups[0].layers[0], lightShape: false) == nil)
    }

    @Test("automatic is system-light; dark layers take system-light")
    func automatic() throws {
        let m = try Self.model(fill: "automatic")
        #expect(C.backgroundFill(m, appearance: nil) == C.presetFill("system-light"))
        #expect(C.automaticDarkFill(m, layer: m.groups[0].layers[0], lightShape: true) == C.presetFill("system-light"))
    }

    @Test("A clear fill stays clear in dark; layers keep their own fill")
    func clearFill() throws {
        let clear = C.IconColor(colorSpaceID: 3, components: [0, 0, 0, 0])
        let m = try Self.model(fill: ["solid": "display-p3:0.00000,0.00000,0.00000,0.00000"], layerFill: Self.ringGradient)
        #expect(C.backgroundFill(m, appearance: .dark) == .solid(clear))
        #expect(C.automaticDarkFill(m, layer: m.groups[0].layers[0], lightShape: true) == nil)
        #expect(C.resolveFill(m.groups[0].layers[0].fills, appearance: .dark) != nil)
    }

    @Test("A plain layer fill gives way in dark, opaque for a solid background")
    func plainLayerFill() throws {
        let half = ["solid": "display-p3:0.90000,0.10000,0.10000,0.50000"]
        let withFill = try Self.model(fill: half, layerFill: Self.ringGradient)
        #expect(withFill.groups[0].layers[0].plainFill)
        #expect(C.resolveFill(withFill.groups[0].layers[0].fills, appearance: nil) != nil)
        #expect(C.automaticDarkFill(withFill, layer: withFill.groups[0].layers[0], lightShape: true) == .solid(Self.red))
        let without = try Self.model(fill: half)
        #expect(C.automaticDarkFill(without, layer: without.groups[0].layers[0], lightShape: true) == .solid(Self.halfRed))
    }

    // MARK: - automatic-gradient (actool 27.2, Xcode 27B52)

    static let navy = C.IconColor(colorSpaceID: 1, components: [0.125, 0.251, 0.376, 1])
    static let darkNavy = C.IconColor(colorSpaceID: 1, components: [0.063, 0.125, 0.188, 1])

    @Test("automatic-gradient is the background of its appearance, not a system preset")
    func automaticGradient() throws {
        let specialized = try C.parseModel(["groups": [["layers": [["image-name": "circle.svg"]]]],
            "fill-specializations": [
                ["value": ["automatic-gradient": "srgb:0.12549,0.25098,0.37647,1.00000"]],
                ["appearance": "dark", "value": ["automatic-gradient": "srgb:0.06275,0.12549,0.18824,1.00000"]],
            ]])
        #expect(C.backgroundFill(specialized, appearance: nil) == .automaticGradient(Self.navy))
        #expect(C.backgroundFill(specialized, appearance: .tinted) == .automaticGradient(Self.navy))
        #expect(C.backgroundFill(specialized, appearance: .dark) == .automaticGradient(Self.darkNavy))

        // A bare automatic-gradient fill: the light background; dark stays system-dark.
        let bare = try Self.model(fill: ["automatic-gradient": "srgb:0.12549,0.25098,0.37647,1.00000"])
        #expect(C.backgroundFill(bare, appearance: nil) == .automaticGradient(Self.navy))
        #expect(C.backgroundFill(bare, appearance: .dark) == C.presetFill("system-dark"))

        // A layer's own automatic gradient is not read (no actool oracle for it).
        let layer = try Self.model(fill: nil, layerFill: ["automatic-gradient": "srgb:0.12549,0.25098,0.37647,1.00000"])
        #expect(C.resolveFill(layer.groups[0].layers[0].fills, appearance: nil) == nil)
    }

    /// Fixtures/IconFill/AutomaticGradient.icon compiled for iphoneos: each
    /// stack's background is a one-stop named gradient with the source color
    /// of its appearance (Apple: light and tinted Gradient-1 = Color-2,
    /// dark Gradient-2 = Color-3; no system-light or system-dark facet).
    @Test("automatic-gradient backgrounds in the compiled icon stack")
    func automaticGradientStack() throws {
        let fixtures = Bundle.module.url(forResource: "IconFill", withExtension: nil, subdirectory: "Fixtures")!
        let result = try C.compile(input: .init(
            name: "AppIcon", directory: fixtures.appendingPathComponent("AutomaticGradient.icon"), idioms: ["iphone"]))
        var gradients: [UInt16: (name: String, stops: [String])] = [:]
        var colors: [String: ColorBody] = [:]
        var stacks: [(Appearance?, IconImageStackBody)] = []
        for rendition in result.renditions {
            switch rendition.body {
            case .namedGradient(let body):
                gradients[UInt16(FacetKeys.nameHash(rendition.name) & 0xFFFF)] = (rendition.name, body.stopColorNames)
            case .color(let body): colors[rendition.name] = body
            case .iconImageStack(let body): stacks.append((rendition.appearance, body))
            default: break
            }
        }
        #expect(!gradients.values.contains { $0.name.hasSuffix("/system-light") || $0.name.hasSuffix("/system-dark") })

        let expected: [Appearance: (String, C.IconColor)] = [
            .light: ("AppIcon_Assets/Gradient-1", Self.navy),
            .tinted: ("AppIcon_Assets/Gradient-1", Self.navy),
            .dark: ("AppIcon_Assets/Gradient-2", Self.darkNavy),
        ]
        #expect(stacks.count == 3)
        for (appearance, stack) in stacks {
            let key = try #require(appearance)
            let (name, color) = try #require(expected[key])
            let background = try #require(stack.children.first)
            #expect(background.part == 247)
            let gradient = try #require(gradients[background.identifier])
            #expect(gradient.name == name)
            #expect(gradient.stops.count == 1)
            let stopName = try #require(gradient.stops.first)
            let stop = try #require(colors[stopName])
            #expect(stop.colorSpaceID == color.colorSpaceID)
            #expect(stop.components == color.components.map { Double(Float($0)) })
        }
    }

    @Test("A one-stop named gradient is byte-identical to actool 27.2")
    func oneStopGradientBytes() {
        // AppIcon_Assets/Gradient-1 from actool 27.2 for AutomaticGradient.icon.
        let apple = "495354430100000000000000000000000000000000000000000000000000000000000000fd03000041707049636f6e5f4173736574732f4772616469656e742d31"
            + String(repeating: "00", count: 103)
            + "1c00000001000000000000003f000000ec030000080000000000000000000000ee0300000400000001000000"
            + "415247470100000000000000000000000000003f000000000000003f0000803f00000000"
            + "1700000041707049636f6e5f4173736574732f436f6c6f722d3200"
        let ours = CSIWriter.namedGradient(
            name: "AppIcon_Assets/Gradient-1",
            body: NamedGradientBody(stopColorNames: ["AppIcon_Assets/Color-2"]))
        #expect(ours.map { String(format: "%02x", $0) }.joined() == apple)
    }

    // MARK: - Icon Composer color spaces (actool 27.2, Xcode 27B52)

    @Test("Icon Composer colors in every color space it writes")
    func colorSpaces() {
        // Components are kept as written, rounded to 3 decimals, in their own space.
        #expect(C.parseColor("srgb:0.12549,0.25098,0.37647,1.00000")
            == C.IconColor(colorSpaceID: 1, components: [0.125, 0.251, 0.376, 1]))
        #expect(C.parseColor("display-p3:0.90000,0.10000,0.10000,0.50000") == Self.halfRed)
        #expect(C.parseColor("extended-srgb:0.00000,0.47843,1.00000,1.00000")
            == C.IconColor(colorSpaceID: 4, components: [0, 0.478, 1, 1]))
        #expect(C.parseColor("extended-srgb:1.20000,-0.10000,0.50000,1.00000")
            == C.IconColor(colorSpaceID: 4, components: [1.2, -0.1, 0.5, 1]))
        #expect(C.parseColor("extended-linear-srgb:0.50000,0.25000,0.12500,1.00000")
            == C.IconColor(colorSpaceID: 5, components: [0.5, 0.25, 0.125, 1]))
        #expect(C.parseColor("extended-gray:1.00000,1.00000") == C.white)
        #expect(C.parseColor("gray:0.75000,0.50000") == C.IconColor(colorSpaceID: 2, components: [0.75, 0.5]))
        // Not a color: an unknown space, a wrong component count, a bad number.
        #expect(C.parseColor("cmyk:0.10000,0.20000,0.30000,0.40000") == nil)
        #expect(C.parseColor("extended-srgb:0.00000,0.47843,1.00000") == nil)
        #expect(C.parseColor("extended-gray:1.00000,1.00000,1.00000") == nil)
        #expect(C.parseColor("srgb:0.1,x,0.3,1,1") == nil)
    }

    /// The flat home-screen render: an extended linear sRGB color is the
    /// sRGB color it encodes to (linear 0.214 is sRGB 0.5), not its raw values.
    @Test("An extended-linear-srgb background renders as its sRGB encoding")
    func extendedLinearRender() throws {
        func center(_ fill: String) throws -> [UInt8] {
            let m = try C.parseModel(["groups": [], "fill": ["solid": fill]])
            let pixels = C.render(model: m, images: [:], appearance: nil)
            let i = (512 * C.canvasSide + 512) * 4
            return Array(pixels[i..<i + 3])
        }
        let linear = try center("extended-linear-srgb:1.00000,0.21404,0.00000,1.00000")
        let srgb = try center("srgb:1.00000,0.50000,0.00000,1.00000")
        #expect(zip(linear, srgb).allSatisfy { abs(Int($0) - Int($1)) <= 1 }, "linear \(linear) vs sRGB \(srgb)")
        // and an sRGB color of the raw values renders differently
        let raw = try center("srgb:1.00000,0.21404,0.00000,1.00000")
        #expect(abs(Int(linear[1]) - Int(raw[1])) > 40, "linear \(linear) vs raw \(raw)")
    }

    @Test("A fill color it can't read is reported, background and layers")
    func unreadableColors() throws {
        let m = try C.parseModel([
            "fill": ["automatic-gradient": "cmyk:0.10000,0.20000,0.30000,0.40000"],
            "groups": [["layers": [
                ["image-name": "a.svg", "fill": ["solid": "extended-srgb:1.00000,1.00000"]],
                ["image-name": "b.svg", "fill-specializations": [
                    ["value": ["linear-gradient": ["srgb:1.00000,1.00000,1.00000,1.00000", "srgb:x,0,0,1"]]],
                    ["appearance": "dark", "value": ["solid": "extended-gray:1.00000,1.00000"]],
                ]],
            ]]],
        ])
        #expect(m.unreadableColors == [
            "cmyk:0.10000,0.20000,0.30000,0.40000", "extended-srgb:1.00000,1.00000", "srgb:x,0,0,1",
        ])
    }

    @Test("The compile warns about a background color it can't read")
    func unreadableColorWarning() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("unreadable-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let icon = root.appendingPathComponent("Bad.icon")
        try fm.createDirectory(at: icon, withIntermediateDirectories: true)
        try Data(#"{"fill":{"automatic-gradient":"cmyk:0.1,0.2,0.3,0.4"},"groups":[]}"#.utf8)
            .write(to: icon.appendingPathComponent("icon.json"))
        let catalog = root.appendingPathComponent("Empty.xcassets")
        try fm.createDirectory(at: catalog, withIntermediateDirectories: true)
        try Data(#"{"info":{"author":"xcode","version":1}}"#.utf8).write(to: catalog.appendingPathComponent("Contents.json"))
        let result = try await XCAssetCompiler(deploymentTarget: "17.0").compile(
            catalog: catalog, appIconName: "Bad",
            iconComposer: .init(name: "Bad", directory: icon, idioms: ["iphone"]))
        #expect(result.warnings == [CompileWarning(
            path: "Bad.icon", message: "icon.json: can't read the color \"cmyk:0.1,0.2,0.3,0.4\"; its fill is left out")])
    }

    /// Fixtures/IconFill/ExtendedSRGB.icon: Icon Composer's default color
    /// picker writes extended-srgb. actool 27.2 compiles its automatic
    /// gradient as a one-stop gradient whose stop is an extended-srgb COLR
    /// (code 4) of the written components, and the dark layer fill as an
    /// extended-srgb white; the home-screen PNG shows the blue background.
    /// An unread extended-srgb color fell back to system-light: a white icon.
    @Test("An extended-srgb automatic-gradient background compiles as actool 27.2")
    func extendedSRGBBackground() throws {
        let fixtures = Bundle.module.url(forResource: "IconFill", withExtension: nil, subdirectory: "Fixtures")!
        let result = try C.compile(input: .init(
            name: "AppIcon", directory: fixtures.appendingPathComponent("ExtendedSRGB.icon"), idioms: ["iphone"]))
        #expect(result.warnings.isEmpty)
        var gradients: [UInt16: (name: String, stops: [String])] = [:]
        var colors: [String: ColorBody] = [:]
        var light: IconImageStackBody?
        for rendition in result.renditions {
            switch rendition.body {
            case .namedGradient(let body):
                gradients[UInt16(FacetKeys.nameHash(rendition.name) & 0xFFFF)] = (rendition.name, body.stopColorNames)
            case .color(let body): colors[rendition.name] = body
            case .iconImageStack(let body) where rendition.appearance == .light: light = body
            default: break
            }
        }
        #expect(!gradients.values.contains { $0.name.hasSuffix("/system-light") })
        let stack = try #require(light)
        let background = try #require(stack.children.first)
        #expect(background.part == 247)
        let gradient = try #require(gradients[background.identifier])
        #expect(gradient.stops.count == 1)
        let stopName = try #require(gradient.stops.first)
        let stop = try #require(colors[stopName])
        #expect(stop.colorSpaceID == 4)
        #expect(stop.components == [0, 0.478, 1, 1].map { Double(Float($0)) })
        #expect(colors.values.contains { $0.colorSpaceID == 4 && $0.components == [1, 1, 1, 1] })

        // The 120 px home-screen icon: the fill's blue where the background
        // shows (left edge, middle row; the circle covers the center).
        let png = try #require(result.appIconBundle.looseFiles.first { $0.name == "AppIcon60x60@2x.png" })
        let image = try C.decodePNG(png.data)
        #expect(image.width == 120)
        let edge = image.pixels[60 * image.width + 10]
        #expect(edge.a == 255)
        // 0, 0.478, 1 in extended sRGB is 0,122,255 (read as linear, the green comes out far higher)
        #expect(abs(Int(edge.r) - 0) <= 3 && abs(Int(edge.g) - 122) <= 3 && abs(Int(edge.b) - 255) <= 3,
                "background pixel \(edge.r),\(edge.g),\(edge.b) is not 0,122,255")
    }
}
