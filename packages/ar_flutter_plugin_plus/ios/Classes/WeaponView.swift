import Flutter
import UIKit
import SceneKit
import ARKit
import CoreMotion

class WeaponViewFactory: NSObject, FlutterPlatformViewFactory {
    private let messenger: FlutterBinaryMessenger

    init(messenger: FlutterBinaryMessenger) {
        self.messenger = messenger
        super.init()
    }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
                arguments args: Any?) -> FlutterPlatformView {
        return WeaponView(frame: frame, viewId: viewId, messenger: messenger)
    }
}

// What is inside pistol_ios.bin: a JSON header, then raw numbers
private struct PistolHeader: Decodable {
    struct Part: Decodable {
        let material: Int
        let vertices: Int
        let skinned: Bool
        let position: [Int]
        let normal: [Int]
        let uv: [Int]
        let index: [Int]
        // the triangles without the forearm
        let glove: [Int]?
        let joints: [Int]?
        let weights: [Int]?
    }
    struct Clip: Decodable {
        let frames: Int
        let matrices: [Int]
    }
    struct Material: Decodable {
        let base: Int
        let mr: Int
        let normal: Int
        let ao: Int
    }
    let fps: Double
    let joints: Int
    let parts: [Part]
    let clips: [String: Clip]
    let images: [[Int]]
    let materials: [Material]
}

private struct PartData {
    let skinned: Bool
    let positions: [Float]
    let normals: [Float]
    let joints: [UInt16]
    let weights: [Float]
    let uv: SCNGeometrySource
    let element: SCNGeometryElement
    let gloveElement: SCNGeometryElement
    let material: SCNMaterial
}

// PHANTOM: the first person pistol and hands on a see-through layer above the camera
class WeaponView: NSObject, FlutterPlatformView, SCNSceneRendererDelegate {
    private let sceneView: SCNView
    private let channel: FlutterMethodChannel
    private let motion = CMMotionManager()
    private let root = SCNNode()
    // where the weapon rests: right of the white circle, turned so all of it shows
    private let pivot = SIMD3<Float>(0, 0.2, 8.13)
    private let offset = SIMD3<Float>(-7.2, -1.7, 4)
    private let flash = SCNNode()
    private let sun = SCNNode()
    private let rim = SCNNode()
    // the camera view under this one, asked how bright the room is
    private weak var arView: ARSCNView?
    private var lightTick = 0
    private var roomLight: CGFloat = 1

    private var parts: [PartData] = []
    private var nodes: [SCNNode] = []
    private var clips: [String: (frames: Int, matrices: [Float])] = [:]
    private var cache: [String: [SCNGeometry]] = [:]
    private var jointCount = 0
    private var fps = 30.0
    private var loaded = false

    // shared between the screen thread and the drawing thread
    private let lock = NSLock()
    private var clip = "idle"
    private var clipStart: TimeInterval = 0
    private var turnX: Float = 0
    private var turnY: Float = 0
    // only the drawing thread uses these
    private var swayX: Float = 0
    private var swayY: Float = 0
    private var lastTime: TimeInterval = 0
    private var shown = ""

    init(frame: CGRect, viewId: Int64, messenger: FlutterBinaryMessenger) {
        sceneView = SCNView(frame: frame)
        channel = FlutterMethodChannel(name: "phantom_weapon_\(viewId)", binaryMessenger: messenger)
        super.init()

        sceneView.backgroundColor = .clear
        sceneView.isOpaque = false
        sceneView.isUserInteractionEnabled = false
        sceneView.antialiasingMode = .multisampling2X
        sceneView.preferredFramesPerSecond = 60
        build()

        sceneView.delegate = self
        sceneView.rendersContinuously = true
        sceneView.isPlaying = true

        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return result(false) }
            switch call.method {
            case "play":
                let args = call.arguments as? [String: Any]
                self.lock.lock()
                self.clip = args?["clip"] as? String ?? "idle"
                self.clipStart = CACurrentMediaTime()
                self.lock.unlock()
                result(self.loaded)
            case "ready":
                result(self.loaded)
            default:
                result(FlutterMethodNotImplemented)
            }
        }

        if motion.isGyroAvailable {
            motion.gyroUpdateInterval = 1.0 / 60
            motion.startGyroUpdates(to: .main) { [weak self] data, _ in
                guard let self = self, let rate = data?.rotationRate else { return }
                self.matchRoomLight()
                let orientation = self.sceneView.window?.windowScene?.interfaceOrientation
                let side: Float = orientation == .landscapeLeft ? -1 : 1
                self.lock.lock()
                // the camera looks along +Z, so screen right is -X
                self.turnX = max(-1.8, min(1.8, -Float(rate.x) * side * 0.9))
                self.turnY = max(-1.5, min(1.5, Float(rate.y) * side * 0.9))
                self.lock.unlock()
            }
        }
    }

    private func findCamera(_ view: UIView) -> ARSCNView? {
        if let found = view as? ARSCNView { return found }
        for child in view.subviews {
            if let found = findCamera(child) { return found }
        }
        return nil
    }

    // follow the room's light, so the black gloves keep their shape in a bright room
    private func matchRoomLight() {
        lightTick += 1
        if lightTick % 10 != 0 { return }
        if arView == nil, let window = sceneView.window { arView = findCamera(window) }
        guard let ambient = arView?.session.currentFrame?.lightEstimate?.ambientIntensity else { return }
        let wanted = max(CGFloat(0.7), min(CGFloat(1.5), ambient / 1000))
        roomLight += (wanted - roomLight) * 0.3
        sun.light?.intensity = 800 * roomLight
        rim.light?.intensity = 700 + 600 * max(CGFloat(0), roomLight - 1)
        sceneView.scene?.lightingEnvironment.intensity = 1.3 * (0.4 + 0.6 * roomLight)
    }

    func view() -> UIView {
        return sceneView
    }

    deinit {
        motion.stopGyroUpdates()
        channel.setMethodCallHandler(nil)
    }

    private func build() {
        let scene = SCNScene()
        sceneView.scene = scene

        let camera = SCNCamera()
        camera.fieldOfView = 50
        camera.projectionDirection = .vertical
        camera.zNear = 0.5
        camera.zFar = 500
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 19, -36)
        eye.look(at: SCNVector3(0, 12.6, 8))
        scene.rootNode.addChildNode(eye)
        sceneView.pointOfView = eye

        // something for the metal to reflect: bright above, dark below
        scene.lightingEnvironment.contents = sky()
        scene.lightingEnvironment.intensity = 1.3

        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.color = UIColor(red: 1, green: 0.97, blue: 0.93, alpha: 1)
        sun.light?.intensity = 800
        sun.look(at: SCNVector3(-0.3, -0.8, 0.5))
        scene.rootNode.addChildNode(sun)

        // a white light from the side, so the black leather shines
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.color = UIColor.white
        rim.light?.intensity = 700
        rim.look(at: SCNVector3(0.8, -0.5, -0.2))
        scene.rootNode.addChildNode(rim)

        // a short warm light on the gun and gloves while the muzzle flashes
        flash.light = SCNLight()
        flash.light?.type = .directional
        flash.light?.color = UIColor(red: 1, green: 0.6, blue: 0.25, alpha: 1)
        flash.light?.intensity = 0
        flash.look(at: SCNVector3(0, -0.4, -1))
        scene.rootNode.addChildNode(flash)

        let radians = Float.pi / 180
        let yaw = simd_quatf(angle: 6 * radians, axis: SIMD3<Float>(0, 1, 0))
        let pitch = simd_quatf(angle: -1 * radians, axis: SIMD3<Float>(1, 0, 0))
        let roll = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 0, 1))
        root.simdPivot = simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0), SIMD4<Float>(0, 1, 0, 0), SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(pivot.x, pivot.y, pivot.z, 1)))
        root.simdOrientation = yaw * pitch * roll
        root.simdPosition = pivot + offset
        scene.rootNode.addChildNode(root)
        load()
    }

    private func sky() -> UIImage {
        let size = CGSize(width: 64, height: 32)
        return UIGraphicsImageRenderer(size: size).image { context in
            let colors = [UIColor(white: 0.95, alpha: 1).cgColor,
                          UIColor(white: 0.24, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
        }
    }

    private func load() {
        let key = FlutterDartProject.lookupKey(forAsset: "assets/models/pistol_ios.bin")
        guard let path = Bundle.main.path(forResource: key, ofType: nil),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              data.count > 4 else {
            NSLog("WeaponView: pistol_ios.bin is missing")
            return
        }
        let length = Int(data[0]) | Int(data[1]) << 8 | Int(data[2]) << 16 | Int(data[3]) << 24
        guard data.count >= 4 + length,
              let header = try? JSONDecoder().decode(
                PistolHeader.self, from: data.subdata(in: 4..<(4 + length))) else {
            NSLog("WeaponView: pistol_ios.bin could not be read")
            return
        }
        let start = 4 + length

        func bytes(_ range: [Int]) -> Data {
            return data.subdata(in: (start + range[0])..<(start + range[0] + range[1]))
        }
        func floats(_ range: [Int]) -> [Float] {
            var out = [Float](repeating: 0, count: range[1] / 4)
            _ = out.withUnsafeMutableBytes { bytes(range).copyBytes(to: $0) }
            return out
        }

        let images = header.images.map { UIImage(data: bytes($0)) }
        let materials: [SCNMaterial] = header.materials.map { m in
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = images[m.base]
            material.roughness.contents = images[m.mr]
            material.roughness.textureComponents = .green
            material.metalness.contents = images[m.mr]
            material.metalness.textureComponents = .blue
            material.normal.contents = images[m.normal]
            material.ambientOcclusion.contents = images[m.ao]
            material.ambientOcclusion.textureComponents = .red
            for property in [material.diffuse, material.roughness, material.metalness,
                             material.normal, material.ambientOcclusion] {
                property.wrapS = .repeat
                property.wrapT = .repeat
                property.mipFilter = .linear
            }
            material.isDoubleSided = true
            return material
        }

        for part in header.parts {
            let uv = SCNGeometrySource(
                data: bytes(part.uv), semantic: .texcoord, vectorCount: part.vertices,
                usesFloatComponents: true, componentsPerVector: 2, bytesPerComponent: 4,
                dataOffset: 0, dataStride: 8)
            let element = SCNGeometryElement(
                data: bytes(part.index), primitiveType: .triangles,
                primitiveCount: part.index[1] / 12, bytesPerIndex: 4)
            var gloveElement = element
            if let g = part.glove {
                gloveElement = SCNGeometryElement(
                    data: bytes(g), primitiveType: .triangles,
                    primitiveCount: g[1] / 12, bytesPerIndex: 4)
            }
            var joints: [UInt16] = []
            var weights: [Float] = []
            if part.skinned, let j = part.joints, let w = part.weights {
                joints = [UInt16](repeating: 0, count: j[1] / 2)
                _ = joints.withUnsafeMutableBytes { bytes(j).copyBytes(to: $0) }
                weights = floats(w)
            }
            parts.append(PartData(
                skinned: part.skinned, positions: floats(part.position),
                normals: floats(part.normal), joints: joints, weights: weights,
                uv: uv, element: element, gloveElement: gloveElement, material: materials[part.material]))
            let node = SCNNode()
            root.addChildNode(node)
            nodes.append(node)
        }
        for (name, value) in header.clips {
            clips[name] = (value.frames, floats(value.matrices))
        }
        jointCount = header.joints
        fps = header.fps
        loaded = clips["idle"] != nil
        show("idle", 0)
    }

    // the shape of every part at one moment of a clip, built once and then kept
    private func geometries(_ name: String, _ frame: Int) -> [SCNGeometry]? {
        let key = "\(name)#\(frame)"
        if let ready = cache[key] { return ready }
        guard let data = clips[name] else { return nil }
        let perFrame = parts.reduce(0) { $0 + ($1.skinned ? jointCount : 1) }
        var first = frame * perFrame * 12
        var result: [SCNGeometry] = []

        for part in parts {
            let count = part.positions.count / 3
            var out = [Float](repeating: 0, count: count * 6)
            var m = [Float](repeating: 0, count: 12)
            for v in 0..<count {
                if part.skinned {
                    for i in 0..<12 { m[i] = 0 }
                    for k in 0..<4 {
                        let weight = part.weights[v * 4 + k]
                        if weight == 0 { continue }
                        let at = first + Int(part.joints[v * 4 + k]) * 12
                        for i in 0..<12 { m[i] += data.matrices[at + i] * weight }
                    }
                } else {
                    for i in 0..<12 { m[i] = data.matrices[first + i] }
                }
                let x = part.positions[v * 3]
                let y = part.positions[v * 3 + 1]
                let z = part.positions[v * 3 + 2]
                out[v * 6] = m[0] * x + m[1] * y + m[2] * z + m[3]
                out[v * 6 + 1] = m[4] * x + m[5] * y + m[6] * z + m[7]
                out[v * 6 + 2] = m[8] * x + m[9] * y + m[10] * z + m[11]
                let a = part.normals[v * 3]
                let b = part.normals[v * 3 + 1]
                let c = part.normals[v * 3 + 2]
                let nx = m[0] * a + m[1] * b + m[2] * c
                let ny = m[4] * a + m[5] * b + m[6] * c
                let nz = m[8] * a + m[9] * b + m[10] * c
                let size = max((nx * nx + ny * ny + nz * nz).squareRoot(), 0.000001)
                out[v * 6 + 3] = nx / size
                out[v * 6 + 4] = ny / size
                out[v * 6 + 5] = nz / size
            }
            first += (part.skinned ? jointCount : 1) * 12

            let raw = out.withUnsafeBufferPointer { Data(buffer: $0) }
            let vertex = SCNGeometrySource(
                data: raw, semantic: .vertex, vectorCount: count, usesFloatComponents: true,
                componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 24)
            let normal = SCNGeometrySource(
                data: raw, semantic: .normal, vectorCount: count, usesFloatComponents: true,
                componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 12, dataStride: 24)
            // the arm only comes into view while reloading
            let element = name == "reload" ? part.element : part.gloveElement
            let geometry = SCNGeometry(sources: [vertex, normal, part.uv], elements: [element])
            geometry.materials = [part.material]
            result.append(geometry)
        }
        cache[key] = result
        return result
    }

    private func show(_ name: String, _ frame: Int) {
        let key = "\(name)#\(frame)"
        if key == shown { return }
        guard let shapes = geometries(name, frame) else { return }
        for (node, shape) in zip(nodes, shapes) { node.geometry = shape }
        shown = key
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if !loaded { return }
        let dt = lastTime == 0 ? 0 : Float(min(max(time - lastTime, 0), 0.05))
        lastTime = time

        let now = CACurrentMediaTime()
        lock.lock()
        var name = clip
        var seconds = max(now - clipStart, 0)
        let targetX = turnX
        let targetY = turnY
        if name != "idle" {
            let length = Double((clips[name]?.frames ?? 1) - 1) / fps
            if clips[name] == nil || seconds >= length {
                clip = "idle"
                name = "idle"
            }
        }
        lock.unlock()
        if name == "idle" { seconds = 0 }

        let last = (clips[name]?.frames ?? 1) - 1
        show(name, min(Int((seconds * fps).rounded()), last))
        flash.light?.intensity = name == "fire" && seconds < 0.07 ? 900 : 0

        // the weapon lags a little behind the turning phone, and breathes
        let ease = 1 - exp(-10 * dt)
        swayX += (targetX - swayX) * ease
        swayY += (targetY - swayY) * ease
        let breath = Float(sin(now * 1.7))
        root.simdPosition = pivot + offset + SIMD3<Float>(swayX, swayY + 0.18 * breath, 0)
    }
}
