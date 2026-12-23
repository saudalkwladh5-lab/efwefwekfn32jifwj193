import UIKit
import Foundation
import ARKit
import GLTFSceneKit
import Combine

// Responsible for creating Renderables and Nodes
class ArModelBuilder: NSObject {

    var iosModelScaleFactor: Float = 0.4

    func makePlane(anchor: ARPlaneAnchor, flutterAssetFile: String?) -> SCNNode {
        let plane = SCNPlane(width: CGFloat(anchor.extent.x), height: CGFloat(anchor.extent.z))
        //Create material
        let material = SCNMaterial()
        let opacity: CGFloat
        
        if let textureSourcePath = flutterAssetFile {
            // Use given asset as plane texture
            let key = FlutterDartProject.lookupKey(forAsset: textureSourcePath)
            if let image = UIImage(named: key, in: Bundle.main,compatibleWith: nil){
                // Asset was found so we can use it
                material.diffuse.contents = image
                material.diffuse.wrapS = .repeat
                material.diffuse.wrapT = .repeat
                plane.materials = [material]
                opacity = 1.0
            } else {
                // Use standard planes
                opacity = 0.3
            }
        } else {
            // Use standard planes
            opacity = 0.3
        }
        
        let planeNode = SCNNode(geometry: plane)
        planeNode.position = SCNVector3Make(anchor.center.x, 0, anchor.center.z)
        // rotate plane by 90 degrees to match the anchor (planes are vertical by default)
        planeNode.eulerAngles.x = -.pi / 2

        planeNode.opacity = opacity

        return planeNode
    }

    func updatePlaneNode(planeNode: SCNNode, anchor: ARPlaneAnchor){
        if let plane = planeNode.geometry as? SCNPlane {
            // Update plane dimensions
            plane.width = CGFloat(anchor.extent.x)
            plane.height = CGFloat(anchor.extent.z)
            // Update texture of planes
            let imageSize: Float = 65 // in mm
            let repeatAmount: Float = 1000 / imageSize //how often per meter we need to repeat the image
            if let gridMaterial = plane.materials.first {
                gridMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(anchor.extent.x * repeatAmount, anchor.extent.z * repeatAmount, 1)
            }
        }
       planeNode.position = SCNVector3Make(anchor.center.x, 0, anchor.center.z)
    }

    // Creates a node from a given gltf2 (.gltf) model in the Flutter assets folder
    func makeNodeFromGltf(name: String, modelPath: String, transformation: Array<NSNumber>?) -> SCNNode? {
        
        var scene: SCNScene
            let node: SCNNode = SCNNode()

        do {
            let resolvedPath = resolveFlutterAssetPath(modelPath)
            if let resolvedPath = resolvedPath {
                let sceneSource = try GLTFSceneSource(path: resolvedPath)
                scene = try sceneSource.scene()
            } else {
                let sceneSource = try GLTFSceneSource(named: modelPath)
                scene = try sceneSource.scene()
            }

            print("iOS ModelBuilder: Scene loaded, processing \(scene.rootNode.childNodes.count) child nodes")
            for child in scene.rootNode.childNodes {
                child.scale = SCNVector3(iosModelScaleFactor, iosModelScaleFactor, iosModelScaleFactor) // Compensate for the different model dimension definitions in iOS and Android (meters vs. millimeters)
                //child.eulerAngles.z = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                //child.eulerAngles.y = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                node.addChildNode(child.flattenedClone())
            }

            node.name = name
            if let transform = transformation {
                node.transform = deserializeMatrix4(transform)
                print("iOS ModelBuilder: Applied transformation to node")
            }

            // Make sure the node is visible and lit
            node.castsShadow = true
            node.isHidden = false
            
            print("iOS ModelBuilder: Node '\(name)' created successfully with \(node.childNodes.count) children")
            return node
        } catch {
            print("iOS ModelBuilder ERROR: \(error.localizedDescription)")
            return nil
        }
    }

    // Creates a node from a given glb model in the Flutter assets folder
    func makeNodeFromGLB(name: String, modelPath: String, transformation: Array<NSNumber>?) -> SCNNode? {
        
        var scene: SCNScene
        let node: SCNNode = SCNNode()

        do {
            let resolvedPath = resolveFlutterAssetPath(modelPath)
            if let resolvedPath = resolvedPath {
                let sceneSource = try GLTFSceneSource(path: resolvedPath)
                scene = try sceneSource.scene()
            } else {
                let sceneSource = try GLTFSceneSource(named: modelPath)
                scene = try sceneSource.scene()
            }

            print("iOS ModelBuilder: GLB scene loaded with \(scene.rootNode.childNodes.count) root children")

            for child in scene.rootNode.childNodes {
                node.addChildNode(makeGLBPart(child, drone: name))
            }

            node.name = name
            if let transform = transformation {
                node.transform = deserializeMatrix4(transform)
            }

            addShadow(to: node, named: name)

            return node
        } catch {
            print("\(error.localizedDescription)")
            return nil
        }
    }

    // centre of each propeller in model units, measured from the GLB files
    private let hubs: [String: [String: SCNVector3]] = [
        "alpha": [
            "propeller_1": SCNVector3(0.2400, 0.0595, 0.2100),
            "propeller_2": SCNVector3(-0.2400, 0.0595, 0.2100),
            "propeller_3": SCNVector3(-0.2400, 0.0595, -0.2100),
            "propeller_4": SCNVector3(0.2400, 0.0595, -0.2100)
        ],
        "phantom": [
            "propeller_1": SCNVector3(0.2800, 0.0645, 0.2300),
            "propeller_2": SCNVector3(-0.2800, 0.0645, 0.2300),
            "propeller_3": SCNVector3(-0.2800, 0.0645, -0.2300),
            "propeller_4": SCNVector3(0.2800, 0.0645, -0.2300)
        ],
        "guardian": [
            "propeller_1": SCNVector3(-0.3700, 0.0855, -0.3000),
            "propeller_2": SCNVector3(-0.3700, -0.0855, -0.3000),
            "propeller_3": SCNVector3(-0.3700, 0.0855, 0.3000),
            "propeller_4": SCNVector3(-0.3700, -0.0855, 0.3000),
            "propeller_5": SCNVector3(0.3700, 0.0855, -0.3000),
            "propeller_6": SCNVector3(0.3700, -0.0855, -0.3000),
            "propeller_7": SCNVector3(0.3700, 0.0855, 0.3000),
            "propeller_8": SCNVector3(0.3700, -0.0855, 0.3000)
        ]
    ]

    // PHANTOM AR: spinning rotors and ground shadows, both run by SceneKit
    // Parts named propeller_* spin around their own centre; the rest load as before
    private func makeGLBPart(_ child: SCNNode, drone: String) -> SCNNode {
        let scale = SCNVector3(iosModelScaleFactor, iosModelScaleFactor, iosModelScaleFactor)
        guard let partName = child.name, let hub = hubs[drone]?[partName] else {
            child.scale = scale
            // the see-through discs are not needed with real spinning blades
            child.isHidden = child.name == "blur_discs"
            return child.flattenedClone()
        }
        child.scale = SCNVector3(1, 1, 1)
        let blades = child.flattenedClone()
        blades.position = SCNVector3(-hub.x, -hub.y, -hub.z)

        let rotor = SCNNode()
        rotor.position = hub
        rotor.addChildNode(blades)
        // diagonal rotors turn the same way; a lower coaxial rotor turns the other way
        let direction: CGFloat = (hub.x * hub.z >= 0) == (hub.y >= 0) ? 1 : -1
        let turn: TimeInterval = drone == "alpha" ? 0.2 : (drone == "phantom" ? 0.22 : 0.24)
        rotor.runAction(.repeatForever(.rotateBy(x: 0, y: direction * 2 * CGFloat.pi, z: 0, duration: turn)))

        let holder = SCNNode()
        holder.scale = scale
        holder.addChildNode(rotor)
        return holder
    }

    // The shadow is a sibling of the drone, lying on the anchor (the ground)
    private func addShadow(to drone: SCNNode, named name: String) {
        // width in metres of each shadow image
        let sizes: [String: CGFloat] = ["alpha": 0.618, "phantom": 0.641, "guardian": 0.727]
        let key = FlutterDartProject.lookupKey(forAsset: "assets/shadows/\(name).png")
        guard let size = sizes[name],
              let path = resolveFlutterAssetPath(key),
              let image = UIImage(contentsOfFile: path) else { return }

        let plane = SCNPlane(width: size, height: size)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.writesToDepthBuffer = false
        plane.materials = [material]

        let flat = SCNNode(geometry: plane)
        flat.eulerAngles.x = -.pi / 2
        flat.renderingOrder = -10
        let shadow = SCNNode()
        shadow.addChildNode(flat)
        shadow.opacity = 0

        drone.runAction(.repeatForever(.customAction(duration: 1) { node, _ in
            guard let ground = node.parent else { return }
            if shadow.parent !== ground { ground.addChildNode(shadow) }
            let height = node.position.y
            shadow.position = SCNVector3(node.position.x, 0.003, node.position.z)
            let matrix = node.transform
            shadow.eulerAngles.y = atan2(matrix.m31, matrix.m33)
            // higher drone: larger and fainter shadow
            let grow = 0.85 + 0.3 * height
            shadow.scale = SCNVector3(grow, 1, grow)
            shadow.opacity = CGFloat(max(0.2, min(0.75, 0.8 - 0.3 * height)))
        }))
    }

    private func resolveFlutterAssetPath(_ assetKey: String) -> String? {
        if let directPath = Bundle.main.path(forResource: assetKey, ofType: nil) {
            return directPath
        }
        if let assetsPath = Bundle.main.path(forResource: assetKey, ofType: nil, inDirectory: "flutter_assets") {
            return assetsPath
        }
        if assetKey.hasPrefix("flutter_assets/") {
            if let prefixedPath = Bundle.main.path(forResource: assetKey, ofType: nil) {
                return prefixedPath
            }
        } else if let prefixedPath = Bundle.main.path(forResource: "flutter_assets/\(assetKey)", ofType: nil) {
            return prefixedPath
        }
        return nil
    }

    // Creates a node from a given gltf2 (.gltf) model in the Flutter assets folder
    func makeNodeFromFileSystemGltf(name: String, modelPath: String, transformation: Array<NSNumber>?) -> SCNNode? {
        
        var scene: SCNScene
        let node: SCNNode = SCNNode()

        do {
            let sceneSource = try GLTFSceneSource(path: modelPath)
            scene = try sceneSource.scene()

            for child in scene.rootNode.childNodes {
                child.scale = SCNVector3(iosModelScaleFactor, iosModelScaleFactor, iosModelScaleFactor) // Compensate for the different model dimension definitions in iOS and Android (meters vs. millimeters)
                //child.eulerAngles.z = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                //child.eulerAngles.y = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                node.addChildNode(child.flattenedClone())
            }

            node.name = name
            if let transform = transformation {
                node.transform = deserializeMatrix4(transform)
            }

            return node
        } catch {
            print("\(error.localizedDescription)")
            return nil
        }
    }
    
    // Creates a node from a given glb model in the app's documents directory
    func makeNodeFromFileSystemGLB(name: String, modelPath: String, transformation: Array<NSNumber>?) -> SCNNode? {
        
        var scene: SCNScene
        let node: SCNNode = SCNNode()

        do {
            let sceneSource = try GLTFSceneSource(path: modelPath)
            scene = try sceneSource.scene()

            for child in scene.rootNode.childNodes {
                child.scale = SCNVector3(iosModelScaleFactor, iosModelScaleFactor, iosModelScaleFactor) // Compensate for the different model dimension definitions in iOS and Android (meters vs. millimeters)
                //child.eulerAngles.z = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                //child.eulerAngles.y = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                node.addChildNode(child.flattenedClone())
            }

            node.name = name
            if let transform = transformation {
                node.transform = deserializeMatrix4(transform)
            }

            return node
        } catch {
            print("\(error.localizedDescription)")
            return nil
        }
    }
    
    // Creates a node form a given glb model path
    func makeNodeFromWebGlb(name: String, modelURL: String, transformation: Array<NSNumber>?) -> Future<SCNNode?, Never> {
        
        return Future {promise in
            var node: SCNNode? = SCNNode()
            
            let handler: (URL?, URLResponse?, Error?) -> Void = {(url: URL?, urlResponse: URLResponse?, error: Error?) -> Void in
                // If response code is not 200, link was invalid, so return
                if ((urlResponse as? HTTPURLResponse)?.statusCode != 200) {
                    print("makeNodeFromWebGltf received non-200 response code")
                    node = nil
                    promise(.success(node))
                } else {
                    guard let fileURL = url else { return }
                    do {
                        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
                        let documentsDirectory = paths[0]
                        let targetURL = documentsDirectory.appendingPathComponent(urlResponse!.url!.lastPathComponent)
                        
                        try? FileManager.default.removeItem(at: targetURL) //remove item if it's already there
                        try FileManager.default.copyItem(at: fileURL, to: targetURL)

                        do {
                            let sceneSource = GLTFSceneSource(url: targetURL)
                            let scene = try sceneSource.scene()

                            for child in scene.rootNode.childNodes {
                                child.scale = SCNVector3(self.iosModelScaleFactor, self.iosModelScaleFactor, self.iosModelScaleFactor) // Compensate for the different model dimension definitions in iOS and Android (meters vs. millimeters)
                                //child.eulerAngles.z = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                                //child.eulerAngles.y = -.pi // Compensate for the different model coordinate definitions in iOS and Android
                                node?.addChildNode(child)
                            }

                            node?.name = name
                            if let transform = transformation {
                                node?.transform = deserializeMatrix4(transform)
                            }
                            /*node?.scale = worldScale
                            node?.position = worldPosition
                            node?.worldOrientation = worldRotation*/

                        } catch {
                            print("\(error.localizedDescription)")
                            node = nil
                        }
                        
                        // Delete file to avoid cluttering device storage (at some point, caching can be included)
                        try FileManager.default.removeItem(at: targetURL)
                        
                        promise(.success(node))
                    } catch {
                        node = nil
                        promise(.success(node))
                    }
                }
                
            }
            
    
            let downloadTask = URLSession.shared.downloadTask(with: URL(string: modelURL)!, completionHandler: handler)
            
            downloadTask.resume()
            
        }
        
    }
    
}
