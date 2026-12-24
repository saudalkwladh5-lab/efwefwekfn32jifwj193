package tech.graaf.franz.ar_flutter_plugin_plus

import android.opengl.Matrix
import android.os.Handler
import android.os.Looper
import android.view.Choreographer
import android.view.Surface
import android.view.TextureView
import android.util.Log
import com.google.android.filament.*
import com.google.android.filament.android.UiHelper
import com.google.android.filament.gltfio.AssetLoader
import com.google.android.filament.gltfio.FilamentAsset
import com.google.android.filament.gltfio.Gltfio
import com.google.android.filament.gltfio.MaterialProvider
import com.google.android.filament.gltfio.ResourceLoader
import com.google.android.filament.gltfio.UbershaderProvider
import java.nio.ByteBuffer
import kotlin.math.atan

internal class ModelRenderer {
    companion object {
        // 1 = normal room; the weapon view follows it
        @Volatile var roomLight = 1f
    }

    private val tag = "ModelRenderer"
    private val mainHandler = Handler(Looper.getMainLooper())

    private var engine: Engine? = null
    private var renderer: Renderer? = null
    private var view: View? = null
    private var scene: Scene? = null
    private var camera: Camera? = null
    private var swapChain: SwapChain? = null
    private var swapChainSurface: Surface? = null

    private var uiHelper: UiHelper? = null
    private var textureView: TextureView? = null
    private var choreographer: Choreographer? = null
    private var frameCallback: Choreographer.FrameCallback? = null
    private var viewportWidth: Int = 0
    private var viewportHeight: Int = 0

    private var lightEntity: Int = 0
    private var fillLightEntity: Int = 0
    private var lightIntensityMultiplier: Float = 1.0f

    private val cameraLock = Any()
    private val cameraViewMatrix = FloatArray(16)
    private val cameraProjectionMatrix = FloatArray(16)
    private var hasCamera = false

    private var materialProvider: MaterialProvider? = null
    private var assetLoader: AssetLoader? = null
    private var resourceLoader: ResourceLoader? = null

    private val modelAssets: MutableMap<String, FilamentAsset> = mutableMapOf()
    private val pendingTransforms: MutableMap<String, FloatArray> = mutableMapOf()

    // PHANTOM AR: propeller centres in model units, measured from the GLB files
    private val hubs = mapOf(
        "alpha" to mapOf(
            "propeller_1" to floatArrayOf(0.2400f, 0.0595f, 0.2100f),
            "propeller_2" to floatArrayOf(-0.2400f, 0.0595f, 0.2100f),
            "propeller_3" to floatArrayOf(-0.2400f, 0.0595f, -0.2100f),
            "propeller_4" to floatArrayOf(0.2400f, 0.0595f, -0.2100f)
        ),
        "phantom" to mapOf(
            "propeller_1" to floatArrayOf(0.2800f, 0.0645f, 0.2300f),
            "propeller_2" to floatArrayOf(-0.2800f, 0.0645f, 0.2300f),
            "propeller_3" to floatArrayOf(-0.2800f, 0.0645f, -0.2300f),
            "propeller_4" to floatArrayOf(0.2800f, 0.0645f, -0.2300f)
        ),
        "guardian" to mapOf(
            "propeller_1" to floatArrayOf(-0.3700f, 0.0855f, -0.3000f),
            "propeller_2" to floatArrayOf(-0.3700f, -0.0855f, -0.3000f),
            "propeller_3" to floatArrayOf(-0.3700f, 0.0855f, 0.3000f),
            "propeller_4" to floatArrayOf(-0.3700f, -0.0855f, 0.3000f),
            "propeller_5" to floatArrayOf(0.3700f, 0.0855f, -0.3000f),
            "propeller_6" to floatArrayOf(0.3700f, -0.0855f, -0.3000f),
            "propeller_7" to floatArrayOf(0.3700f, 0.0855f, 0.3000f),
            "propeller_8" to floatArrayOf(0.3700f, -0.0855f, 0.3000f)
        )
    )

    private class Rotor(val entity: Int, val hub: FloatArray, val degreesPerSecond: Float)
    private val rotors: MutableMap<String, List<Rotor>> = mutableMapOf()
    private val shadowAssets: MutableMap<String, FilamentAsset> = mutableMapOf()
    private val rotorMatrix = FloatArray(16)

    private fun setUpDrone(name: String, asset: FilamentAsset, scene: Scene) {
        val drone = hubs[name] ?: return
        val turnSeconds = when (name) {
            "alpha" -> 0.2f
            "phantom" -> 0.22f
            else -> 0.24f
        }
        rotors[name] = drone.mapNotNull { (part, hub) ->
            val entity = asset.getFirstEntityByName(part)
            // diagonal rotors turn the same way; a lower coaxial rotor turns the other way
            val direction = if ((hub[0] * hub[2] >= 0f) == (hub[1] >= 0f)) 1f else -1f
            if (entity == 0) null else Rotor(entity, hub, direction * 360f / turnSeconds)
        }
        // the see-through discs are not needed with real spinning blades
        val discs = asset.getFirstEntityByName("blur_discs")
        if (discs != 0) scene.removeEntity(discs)
    }

    private fun spinRotors(frameTimeNanos: Long) {
        val transforms = engine?.transformManager ?: return
        val seconds = frameTimeNanos / 1e9
        rotors.values.forEach { drone ->
            drone.forEach { rotor ->
                val angle = ((seconds * rotor.degreesPerSecond) % 360.0).toFloat()
                val hub = rotor.hub
                Matrix.setIdentityM(rotorMatrix, 0)
                Matrix.translateM(rotorMatrix, 0, hub[0], hub[1], hub[2])
                Matrix.rotateM(rotorMatrix, 0, angle, 0f, 1f, 0f)
                Matrix.translateM(rotorMatrix, 0, -hub[0], -hub[1], -hub[2])
                val instance = transforms.getInstance(rotor.entity)
                if (instance != 0) transforms.setTransform(instance, rotorMatrix)
            }
        }
    }

    fun loadShadow(name: String, data: ByteArray) {
        mainHandler.post {
            ensureEngine()
            val assetLoader = assetLoader ?: return@post
            val resourceLoader = resourceLoader ?: return@post
            val scene = scene ?: return@post

            val buffer = ByteBuffer.allocateDirect(data.size)
            buffer.put(data)
            buffer.flip()

            val asset = assetLoader.createAsset(buffer) ?: return@post
            resourceLoader.loadResources(asset)
            asset.releaseSourceData()
            shadowAssets[name] = asset
            setShadowOpacity(asset, 0f)
            scene.addEntities(asset.entities)
        }
    }

    fun updateShadow(name: String, modelMatrix: FloatArray, opacity: Float) {
        val matrixCopy = modelMatrix.clone()
        mainHandler.post {
            val asset = shadowAssets[name] ?: return@post
            applyTransform(asset, matrixCopy)
            setShadowOpacity(asset, opacity)
        }
    }

    private fun setShadowOpacity(asset: FilamentAsset, opacity: Float) {
        val renderables = engine?.renderableManager ?: return
        asset.entities.forEach { entity ->
            val instance = renderables.getInstance(entity)
            if (instance != 0) {
                renderables.getMaterialInstanceAt(instance, 0)
                    .setParameter("baseColorFactor", 0f, 0f, 0f, opacity)
            }
        }
    }

    fun attachTextureView(textureView: TextureView) {
        if (this.textureView === textureView) return
        this.textureView = textureView
        mainHandler.post {
            ensureUiHelper()
            uiHelper?.attachTo(textureView)
            startRenderLoop()
        }
    }

    fun updateCamera(viewMatrix: FloatArray, projectionMatrix: FloatArray) {
        synchronized(cameraLock) {
            System.arraycopy(viewMatrix, 0, cameraViewMatrix, 0, 16)
            System.arraycopy(projectionMatrix, 0, cameraProjectionMatrix, 0, 16)
            hasCamera = true
        }
    }

    fun updateLightEstimate(lightEstimate: com.google.ar.core.LightEstimate) {
        mainHandler.post {
            val engine = engine ?: return@post
            if (lightEntity == 0) return@post
            val lightManager = engine.lightManager
            val instance = lightManager.getInstance(lightEntity)
            if (instance == 0) return@post
            val fillInstance = if (fillLightEntity != 0) lightManager.getInstance(fillLightEntity) else 0

            val primaryBaseIntensity = 100000.0f * lightIntensityMultiplier
            val fillBaseIntensity = 20000.0f * lightIntensityMultiplier

            if (lightEstimate.state == com.google.ar.core.LightEstimate.State.VALID) {
                val colorCorrection = FloatArray(4)
                lightEstimate.getColorCorrection(colorCorrection, 0)
                val pixelIntensity = lightEstimate.pixelIntensity
                roomLight = (pixelIntensity / 0.45f).coerceIn(0.55f, 1.2f)
                lightManager.setColor(instance, colorCorrection[0], colorCorrection[1], colorCorrection[2])
                lightManager.setIntensity(instance, primaryBaseIntensity * pixelIntensity)
                if (fillInstance != 0) {
                    lightManager.setColor(fillInstance, 1.0f, 1.0f, 1.0f)
                    lightManager.setIntensity(fillInstance, fillBaseIntensity * pixelIntensity)
                }
            } else {
                lightManager.setColor(instance, 1.0f, 1.0f, 1.0f)
                lightManager.setIntensity(instance, primaryBaseIntensity)
                if (fillInstance != 0) {
                    lightManager.setColor(fillInstance, 1.0f, 1.0f, 1.0f)
                    lightManager.setIntensity(fillInstance, fillBaseIntensity)
                }
            }
        }
    }

    fun setLightIntensityMultiplier(multiplier: Float) {
        val clamped = if (multiplier.isFinite()) multiplier else 1.0f
        lightIntensityMultiplier = if (clamped <= 0f) 0.01f else clamped
        mainHandler.post {
            val engine = engine ?: return@post
            if (lightEntity == 0) return@post
            val lightManager = engine.lightManager
            val instance = lightManager.getInstance(lightEntity)
            if (instance != 0) {
                lightManager.setIntensity(instance, 100000.0f * lightIntensityMultiplier)
            }
            if (fillLightEntity != 0) {
                val fillInstance = lightManager.getInstance(fillLightEntity)
                if (fillInstance != 0) {
                    lightManager.setIntensity(fillInstance, 20000.0f * lightIntensityMultiplier)
                }
            }
        }
    }

    fun loadGlb(name: String, data: ByteArray) {
        mainHandler.post {
            ensureEngine()
            val assetLoader = assetLoader ?: return@post
            val resourceLoader = resourceLoader ?: return@post
            val scene = scene ?: return@post

            val buffer = ByteBuffer.allocateDirect(data.size)
            buffer.put(data)
            buffer.flip()

            val asset = assetLoader.createAsset(buffer)
            if (asset == null) {
                Log.e(tag, "Failed to create GLB asset for $name")
                return@post
            }
            resourceLoader.loadResources(asset)
            asset.releaseSourceData()
            scene.addEntities(asset.entities)
            setUpDrone(name, asset, scene)
            modelAssets[name] = asset
            pendingTransforms[name]?.let { transform ->
                applyTransform(asset, transform)
            }
        }
    }

    fun loadGltf(name: String, json: ByteArray, resources: Map<String, ByteArray>) {
        mainHandler.post {
            ensureEngine()
            val assetLoader = assetLoader ?: return@post
            val resourceLoader = resourceLoader ?: return@post
            val scene = scene ?: return@post

            val jsonBuffer = ByteBuffer.allocateDirect(json.size)
            jsonBuffer.put(json)
            jsonBuffer.flip()

            val asset = assetLoader.createAsset(jsonBuffer)
            if (asset == null) {
                Log.e(tag, "Failed to create glTF asset for $name")
                return@post
            }

            for ((uri, bytes) in resources) {
                val resBuffer = ByteBuffer.allocateDirect(bytes.size)
                resBuffer.put(bytes)
                resBuffer.flip()
                resourceLoader.addResourceData(uri, resBuffer)
            }

            resourceLoader.loadResources(asset)
            resourceLoader.evictResourceData()
            asset.releaseSourceData()
            scene.addEntities(asset.entities)
            modelAssets[name] = asset
            pendingTransforms[name]?.let { transform ->
                applyTransform(asset, transform)
            }
        }
    }

    fun updateTransform(name: String, modelMatrix: FloatArray) {
        val matrixCopy = modelMatrix.clone()
        mainHandler.post {
            pendingTransforms[name] = matrixCopy
            val asset = modelAssets[name] ?: return@post
            applyTransform(asset, matrixCopy)
        }
    }

    fun removeModel(name: String) {
        mainHandler.post {
            val scene = scene ?: return@post
            rotors.remove(name)
            shadowAssets.remove(name)?.let {
                scene.removeEntities(it.entities)
                assetLoader?.destroyAsset(it)
            }
            val asset = modelAssets.remove(name) ?: return@post
            scene.removeEntities(asset.entities)
            assetLoader?.destroyAsset(asset)
            pendingTransforms.remove(name)
        }
    }

    fun destroy() {
        mainHandler.post {
            stopRenderLoop()
            uiHelper?.detach()
            uiHelper = null

            val engine = engine ?: return@post

            modelAssets.values.forEach { asset ->
                scene?.removeEntities(asset.entities)
                assetLoader?.destroyAsset(asset)
            }
            modelAssets.clear()
            shadowAssets.values.forEach { asset ->
                scene?.removeEntities(asset.entities)
                assetLoader?.destroyAsset(asset)
            }
            shadowAssets.clear()
            rotors.clear()

            resourceLoader?.destroy()
            assetLoader?.destroy()
            materialProvider?.destroy()

            renderer?.let { engine.destroyRenderer(it) }
            view?.let { engine.destroyView(it) }
            scene?.let { engine.destroyScene(it) }
            camera?.let { engine.destroyCameraComponent(camera!!.entity) }
            if (lightEntity != 0) {
                engine.destroyEntity(lightEntity)
                lightEntity = 0
            }
            if (fillLightEntity != 0) {
                engine.destroyEntity(fillLightEntity)
                fillLightEntity = 0
            }
            destroySwapChain()

            engine.destroy()

            this.engine = null
            renderer = null
            view = null
            scene = null
            camera = null
            materialProvider = null
            assetLoader = null
            resourceLoader = null
        }
    }

    private fun createSwapChainIfNeeded(surface: Surface) {
        val engine = engine ?: return
        if (swapChain != null && swapChainSurface === surface) return
        swapChain?.let { engine.destroySwapChain(it) }
        swapChain = engine.createSwapChain(surface, uiHelper?.swapChainFlags ?: 0L)
        swapChainSurface = surface
    }

    private fun destroySwapChain() {
        val engine = engine ?: return
        swapChain?.let { engine.destroySwapChain(it) }
        swapChain = null
        swapChainSurface = null
    }

    private fun ensureEngine() {
        if (engine != null) return
        Filament.init()
        Gltfio.init()
        engine = Engine.create()
        renderer = engine!!.createRenderer()
        renderer!!.clearOptions = Renderer.ClearOptions().apply {
            clear = true
            clearColor = floatArrayOf(0f, 0f, 0f, 0f)
        }
        scene = engine!!.createScene()
        view = engine!!.createView()
        camera = engine!!.createCamera(EntityManager.get().create())

        materialProvider = UbershaderProvider(engine!!)
        assetLoader = AssetLoader(engine!!, materialProvider!!, EntityManager.get())
        resourceLoader = ResourceLoader(engine!!)

        view!!.scene = scene
        view!!.camera = camera
        view!!.blendMode = View.BlendMode.TRANSLUCENT
        view!!.isPostProcessingEnabled = true

        lightEntity = EntityManager.get().create()
        LightManager.Builder(LightManager.Type.DIRECTIONAL)
            .direction(0.0f, -1.0f, -0.5f)
            .color(1.0f, 1.0f, 1.0f)
            .intensity(100000.0f)
            .build(engine!!, lightEntity)
        scene!!.addEntity(lightEntity)

        fillLightEntity = EntityManager.get().create()
        LightManager.Builder(LightManager.Type.DIRECTIONAL)
            .direction(0.2f, -0.3f, 0.9f)
            .color(1.0f, 1.0f, 1.0f)
            .intensity(20000.0f)
            .build(engine!!, fillLightEntity)
        scene!!.addEntity(fillLightEntity)
    }

    private fun ensureUiHelper() {
        if (uiHelper != null) return
        uiHelper = UiHelper(UiHelper.ContextErrorPolicy.DONT_CHECK)
        uiHelper?.isOpaque = false
        uiHelper?.setRenderCallback(object : UiHelper.RendererCallback {
            override fun onNativeWindowChanged(surface: Surface) {
                ensureEngine()
                createSwapChainIfNeeded(surface)
            }

            override fun onDetachedFromSurface() {
                destroySwapChain()
            }

            override fun onResized(width: Int, height: Int) {
                viewportWidth = width
                viewportHeight = height
                view?.viewport = Viewport(0, 0, width, height)
            }
        })
    }

    private fun startRenderLoop() {
        if (choreographer != null) return
        choreographer = Choreographer.getInstance()
        frameCallback = Choreographer.FrameCallback { frameTimeNanos ->
            spinRotors(frameTimeNanos)
            renderFrame()
            choreographer?.postFrameCallback(frameCallback)
        }
        choreographer?.postFrameCallback(frameCallback)
    }

    private fun stopRenderLoop() {
        frameCallback?.let { choreographer?.removeFrameCallback(it) }
        frameCallback = null
        choreographer = null
    }

    private fun renderFrame() {
        val renderer = renderer ?: return
        val view = this.view ?: return
        val swapChain = this.swapChain ?: return
        val camera = this.camera ?: return
        if (!hasCamera) return

        if (viewportWidth == 0 || viewportHeight == 0) {
            val tv = textureView
            val w = tv?.width ?: 0
            val h = tv?.height ?: 0
            if (w > 0 && h > 0) {
                viewportWidth = w
                viewportHeight = h
                view.viewport = Viewport(0, 0, w, h)
            }
        }

        val viewMatrix = FloatArray(16)
        val projectionMatrix = FloatArray(16)
        synchronized(cameraLock) {
            System.arraycopy(cameraViewMatrix, 0, viewMatrix, 0, 16)
            System.arraycopy(cameraProjectionMatrix, 0, projectionMatrix, 0, 16)
        }

        val inverseView = FloatArray(16)
        Matrix.invertM(inverseView, 0, viewMatrix, 0)
        camera.setModelMatrix(inverseView)

        val m00 = projectionMatrix[0]
        val m11 = projectionMatrix[5]
        val aspect = if (m00 != 0f) (m11 / m00).toDouble() else 1.0
        val fovY = 2.0 * atan(1.0 / m11)
        val fovDegrees = Math.toDegrees(fovY)
        camera.setProjection(fovDegrees, aspect, 0.1, 100.0, Camera.Fov.VERTICAL)

        if (renderer.beginFrame(swapChain, 0L)) {
            renderer.render(view)
            renderer.endFrame()
        }
    }

    private fun applyTransform(asset: FilamentAsset, modelMatrix: FloatArray) {
        val engine = engine ?: return
        val transformManager = engine.transformManager
        val instance = transformManager.getInstance(asset.root)
        if (instance != 0) {
            transformManager.setTransform(instance, modelMatrix)
        }
    }
}
