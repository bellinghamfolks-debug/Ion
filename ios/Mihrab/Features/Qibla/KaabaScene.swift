import SwiftUI
import SceneKit
import UIKit

/// A 3D Kaaba built in code with physically based materials: the black kiswah with a woven
/// sheen, the gold band of calligraphy at two-thirds height, the gold door on the north-east
/// face, the silver frame of the Black Stone at the eastern corner, the low curved wall of
/// Hijr Ismail, and the white marble of the mataf. The scene turns with the phone so the
/// Kaaba comes to face the viewer when the phone points to the Qibla.
struct KaabaSceneView: UIViewRepresentable {
    /// Degrees between where the phone points and the Qibla (0 = facing it).
    let offset: Double

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = KaabaScene.make()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = false
        view.allowsCameraControl = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        guard let pivot = view.scene?.rootNode.childNode(withName: "pivot", recursively: false) else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.35
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
        // The door side faces the camera when aligned; turning the phone turns the scene the other way.
        pivot.eulerAngles.y = Float(offset * .pi / 180) + .pi * 0.22
        SCNTransaction.commit()
    }
}

enum KaabaScene {
    // Real proportions in metres (approximate): height 13.1, sides 11.03 × 12.86.
    static let height: CGFloat = 13.1, width: CGFloat = 11.03, depth: CGFloat = 12.86

    static func make() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = environmentImage()
        scene.lightingEnvironment.intensity = 1.2

        let pivot = SCNNode()
        pivot.name = "pivot"
        scene.rootNode.addChildNode(pivot)

        // Mataf: white marble disc with faint rings.
        let floor = SCNCylinder(radius: 26, height: 0.05)
        let marble = pbr(diffuse: matafTexture(), roughness: 0.45, metalness: 0)
        marble.transparencyMode = .aOne
        marble.blendMode = .alpha
        marble.writesToDepthBuffer = true
        floor.firstMaterial = marble
        let floorNode = SCNNode(geometry: floor)
        floorNode.position.y = -0.1
        pivot.addChildNode(floorNode)

        // Kiswah body.
        let body = SCNBox(width: width, height: height, length: depth, chamferRadius: 0.05)
        let cloth = pbr(diffuse: kiswahTexture(), roughness: 0.62, metalness: 0)
        cloth.normal.contents = weaveNormal()
        cloth.normal.intensity = 0.6
        body.materials = [cloth]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position.y = Float(height / 2)
        bodyNode.castsShadow = true
        pivot.addChildNode(bodyNode)

        // Hizam: the band of calligraphy at two-thirds height.
        let band = SCNBox(width: width + 0.06, height: 0.95, length: depth + 0.06, chamferRadius: 0.02)
        let bandMaterial = pbr(diffuse: bandTexture(), roughness: 0.3, metalness: 0.85)
        bandMaterial.emission.contents = UIColor(red: 0.12, green: 0.09, blue: 0.03, alpha: 1)
        band.materials = [bandMaterial]
        let bandNode = SCNNode(geometry: band)
        bandNode.position.y = Float(height * 0.66)
        pivot.addChildNode(bandNode)

        // Door on the north-east face, raised above the ground, near the eastern corner.
        let door = SCNBox(width: 1.9, height: 3.1, length: 0.18, chamferRadius: 0.03)
        door.materials = [pbr(diffuse: doorTexture(), roughness: 0.25, metalness: 1)]
        let doorNode = SCNNode(geometry: door)
        doorNode.position = SCNVector3(Float(width / 2 - 3.2), 2.2 + 1.55, Float(depth / 2 + 0.05))
        pivot.addChildNode(doorNode)

        // Black Stone in its silver frame at the eastern corner.
        let stoneFrame = SCNTorus(ringRadius: 0.32, pipeRadius: 0.07)
        stoneFrame.materials = [pbr(diffuse: UIColor(white: 0.85, alpha: 1), roughness: 0.2, metalness: 1)]
        let stoneNode = SCNNode(geometry: stoneFrame)
        stoneNode.eulerAngles.x = .pi / 2
        stoneNode.eulerAngles.y = .pi / 4
        stoneNode.position = SCNVector3(Float(width / 2 + 0.02), 1.5, Float(depth / 2 + 0.02))
        pivot.addChildNode(stoneNode)

        // Hijr Ismail: a low semicircular marble wall against the north-west face.
        let arc = UIBezierPath()
        let outerR: CGFloat = 7.2, innerR: CGFloat = 6.6
        arc.addArc(withCenter: .zero, radius: outerR, startAngle: .pi / 2, endAngle: 3 * .pi / 2, clockwise: true)
        arc.addLine(to: CGPoint(x: 0, y: -innerR))
        arc.addArc(withCenter: .zero, radius: innerR, startAngle: 3 * .pi / 2, endAngle: .pi / 2, clockwise: false)
        arc.close()
        arc.flatness = 0.05
        let hijr = SCNShape(path: arc, extrusionDepth: 1.3)
        hijr.chamferRadius = 0.05
        hijr.materials = [pbr(diffuse: UIColor(red: 0.93, green: 0.92, blue: 0.88, alpha: 1), roughness: 0.4, metalness: 0)]
        let hijrNode = SCNNode(geometry: hijr)
        hijrNode.eulerAngles.x = -.pi / 2
        hijrNode.position = SCNVector3(Float(-width / 2), 0.65, 0)
        hijrNode.castsShadow = true
        pivot.addChildNode(hijrNode)

        // Lights: warm sun with soft shadows, cool fill.
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1100
        sun.light?.color = UIColor(red: 1, green: 0.95, blue: 0.86, alpha: 1)
        sun.light?.castsShadow = true
        sun.light?.shadowMode = .deferred
        sun.light?.shadowRadius = 6
        sun.light?.shadowSampleCount = 16
        sun.light?.shadowColor = UIColor(white: 0, alpha: 0.45)
        sun.eulerAngles = SCNVector3(-0.9, 0.6, 0)
        scene.rootNode.addChildNode(sun)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 260
        fill.light?.color = UIColor(red: 0.75, green: 0.8, blue: 1, alpha: 1)
        scene.rootNode.addChildNode(fill)

        // Camera: slightly above, looking at the door face.
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 34
        camera.camera?.wantsHDR = true
        camera.camera?.bloomIntensity = 0.25
        camera.camera?.bloomThreshold = 0.85
        camera.camera?.wantsExposureAdaptation = false
        camera.position = SCNVector3(0, 14, 38)
        camera.look(at: SCNVector3(0, 6, 0))
        scene.rootNode.addChildNode(camera)
        return scene
    }

    private static func pbr(diffuse: Any, roughness: CGFloat, metalness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = diffuse
        m.roughness.contents = roughness
        m.metalness.contents = metalness
        return m
    }

    // MARK: Textures drawn in code

    private static func kiswahTexture() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(white: 0.045, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            // Faint woven pattern of the kiswah's jacquard.
            UIColor(white: 0.09, alpha: 1).setStroke()
            for i in stride(from: 0, to: 512, by: 32) {
                for j in stride(from: 0, to: 512, by: 32) {
                    let r = CGRect(x: i + 6, y: j + 6, width: 20, height: 20)
                    let path = UIBezierPath(ovalIn: r)
                    path.lineWidth = 1
                    path.stroke()
                }
            }
        }
    }

    private static func weaveNormal() -> UIImage {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(red: 0.5, green: 0.5, blue: 1, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            for y in stride(from: 0, to: 256, by: 4) {
                UIColor(red: 0.5, green: y % 8 == 0 ? 0.56 : 0.44, blue: 1, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: CGFloat(y), width: 256, height: 2))
            }
        }
    }

    private static func bandTexture() -> UIImage {
        let size = CGSize(width: 2048, height: 128)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(white: 0.03, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let gold = UIColor(red: 0.85, green: 0.68, blue: 0.33, alpha: 1)
            gold.setFill()
            ctx.fill(CGRect(x: 0, y: 6, width: size.width, height: 4))
            ctx.fill(CGRect(x: 0, y: size.height - 10, width: size.width, height: 4))
            let text = "لا إله إلا الله محمد رسول الله ۞ "
            let font = UIFont(name: FontRegistry.quranFontName, size: 70) ?? UIFont.systemFont(ofSize: 64, weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: gold]
            let one = (text as NSString).size(withAttributes: attrs)
            var x: CGFloat = 0
            while x < size.width {
                (text as NSString).draw(at: CGPoint(x: x, y: (size.height - one.height) / 2), withAttributes: attrs)
                x += one.width
            }
        }
    }

    private static func doorTexture() -> UIImage {
        let size = CGSize(width: 256, height: 400)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(red: 0.82, green: 0.64, blue: 0.3, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.55, green: 0.4, blue: 0.15, alpha: 1).setStroke()
            for k in 0..<5 {
                let r = CGRect(x: 18, y: 18 + CGFloat(k) * 74, width: 220, height: 62)
                let p = UIBezierPath(roundedRect: r, cornerRadius: 6)
                p.lineWidth = 3
                p.stroke()
            }
            let mid = UIBezierPath(rect: CGRect(x: 126, y: 10, width: 4, height: 380))
            UIColor(red: 0.55, green: 0.4, blue: 0.15, alpha: 1).setFill()
            mid.fill()
        }
    }

    /// White marble with faint rings, fading to transparent at the edge so the floor melts into the night.
    private static func matafTexture() -> UIImage {
        let size = CGSize(width: 1024, height: 1024)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(red: 0.9, green: 0.89, blue: 0.86, alpha: 1).cgColor,
                          UIColor(red: 0.8, green: 0.79, blue: 0.76, alpha: 0.85).cgColor,
                          UIColor(red: 0.6, green: 0.6, blue: 0.62, alpha: 0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
                cg.drawRadialGradient(g, startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
                                      endCenter: CGPoint(x: 512, y: 512), endRadius: 512, options: [])
            }
            for r in stride(from: 60, to: 420, by: 46) {
                let alpha = 0.35 * (1 - CGFloat(r) / 480)
                UIColor(red: 0.7, green: 0.69, blue: 0.66, alpha: alpha).setStroke()
                let p = UIBezierPath(ovalIn: CGRect(x: 512 - CGFloat(r), y: 512 - CGFloat(r), width: CGFloat(r) * 2, height: CGFloat(r) * 2))
                p.lineWidth = 2
                p.stroke()
            }
        }
    }

    /// A simple sky for reflections on the gold.
    private static func environmentImage() -> UIImage {
        let size = CGSize(width: 512, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(red: 0.55, green: 0.68, blue: 0.9, alpha: 1).cgColor,
                          UIColor(red: 1, green: 0.93, blue: 0.82, alpha: 1).cgColor,
                          UIColor(red: 0.85, green: 0.83, blue: 0.8, alpha: 1).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
        }
    }
}
