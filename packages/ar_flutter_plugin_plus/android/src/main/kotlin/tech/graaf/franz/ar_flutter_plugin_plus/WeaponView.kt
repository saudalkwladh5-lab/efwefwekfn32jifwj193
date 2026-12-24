package tech.graaf.franz.ar_flutter_plugin_plus

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.opengl.Matrix
import android.util.Log
import android.view.Choreographer
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.view.WindowManager
import com.google.android.filament.*
import com.google.android.filament.android.UiHelper
import com.google.android.filament.gltfio.AssetLoader
import com.google.android.filament.gltfio.FilamentAsset
import com.google.android.filament.gltfio.Gltfio
import com.google.android.filament.gltfio.ResourceLoader
import com.google.android.filament.gltfio.UbershaderProvider
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.exp
import kotlin.math.sin

class WeaponViewFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView =
        WeaponView(context!!, messenger, viewId)
}

// PHANTOM: the first person pistol and hands, drawn on a see-through layer of its own,
// so it looks the same with ARCore and without it
private class WeaponView(
    private val context: Context,
    messenger: BinaryMessenger,
    viewId: Int
) : PlatformView, SensorEventListener, Choreographer.FrameCallback {
    private val textureView = TextureView(context).apply { isOpaque = false }
    private val channel = MethodChannel(messenger, "phantom_weapon_$viewId")
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager

    private val engine: Engine
    private val renderer: Renderer
    private val scene: Scene
    private val view: com.google.android.filament.View
    private val camera: Camera
    private val cameraEntity: Int
    private val materials: UbershaderProvider
    private val loader: AssetLoader
    private val resources: ResourceLoader
    private val grading: ColorGrading
    private val sky: Texture
    private val ambient: IndirectLight
    private val sun: Int
    private val flash: Int
    private var asset: FilamentAsset? = null
    private var swapChain: SwapChain? = null
    private val uiHelper = UiHelper(UiHelper.ContextErrorPolicy.DONT_CHECK)

    private val clips = HashMap<String, Int>()
    private var clip = "idle"
    private var clipStart = 0L
    private var lastFrame = 0L
    // how far the weapon lags behind the turning phone
    private var swayX = 0f
    private var swayY = 0f
    private var turnX = 0f
    private var turnY = 0f
    private val rootMatrix = FloatArray(16)

    init {
        Filament.init()
        Gltfio.init()
        engine = Engine.create()
        renderer = engine.createRenderer()
        renderer.clearOptions = Renderer.ClearOptions().apply {
            clear = true
            clearColor = floatArrayOf(0f, 0f, 0f, 0f)
        }
        scene = engine.createScene()
        view = engine.createView()
        cameraEntity = EntityManager.get().create()
        camera = engine.createCamera(cameraEntity)
        view.scene = scene
        view.camera = camera
        view.blendMode = com.google.android.filament.View.BlendMode.TRANSLUCENT
        // keep the model's colours as they were painted
        grading = ColorGrading.Builder().toneMapper(ToneMapper.Linear()).build(engine)
        view.colorGrading = grading

        camera.lookAt(0.0, 19.0, -36.0, 0.0, 12.6, 8.0, 0.0, 1.0, 0.0)
        camera.setExposure(16f, 1f / 125f, 100f)

        sun = light(-0.3f, -0.8f, 0.5f, 1f, 0.97f, 0.93f, 55000f)
        flash = light(0f, -0.4f, -1f, 1f, 0.6f, 0.25f, 0f)
        sky = gradientSky()
        ambient = IndirectLight.Builder()
            .reflections(sky)
            .irradiance(1, floatArrayOf(0.7f, 0.7f, 0.72f))
            .intensity(24000f)
            .build(engine)
        scene.indirectLight = ambient

        materials = UbershaderProvider(engine)
        loader = AssetLoader(engine, materials, EntityManager.get())
        resources = ResourceLoader(engine)
        load()

        uiHelper.isOpaque = false
        uiHelper.renderCallback = object : UiHelper.RendererCallback {
            override fun onNativeWindowChanged(surface: Surface) {
                swapChain?.let { engine.destroySwapChain(it) }
                swapChain = engine.createSwapChain(surface, uiHelper.swapChainFlags)
            }

            override fun onDetachedFromSurface() {
                swapChain?.let {
                    engine.destroySwapChain(it)
                    engine.flushAndWait()
                }
                swapChain = null
            }

            override fun onResized(width: Int, height: Int) {
                view.viewport = Viewport(0, 0, width, height)
                camera.setProjection(
                    50.0, width.toDouble() / height, 0.5, 500.0, Camera.Fov.VERTICAL)
            }
        }
        uiHelper.attachTo(textureView)

        sensors.getDefaultSensor(Sensor.TYPE_GYROSCOPE)?.let {
            sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    clip = call.argument<String>("clip") ?: "idle"
                    clipStart = System.nanoTime()
                    result.success(asset != null)
                }
                "ready" -> result.success(asset != null)
                else -> result.notImplemented()
            }
        }
        Choreographer.getInstance().postFrameCallback(this)
    }

    private fun light(
        x: Float, y: Float, z: Float, r: Float, g: Float, b: Float, lux: Float
    ): Int {
        val entity = EntityManager.get().create()
        LightManager.Builder(LightManager.Type.DIRECTIONAL)
            .direction(x, y, z)
            .color(r, g, b)
            .intensity(lux)
            .build(engine, entity)
        scene.addEntity(entity)
        return entity
    }

    // something for the metal to reflect: bright above, dark below
    private fun gradientSky(): Texture {
        val size = 16
        val pixels = ByteBuffer.allocateDirect(size * size * 6 * 4).order(ByteOrder.nativeOrder())
        // faces in the order +x, -x, +y, -y, +z, -z
        for (face in 0 until 6) for (row in 0 until size) for (col in 0 until size) {
            val v = (row + 0.5f) / size * 2f - 1f
            val u = (col + 0.5f) / size * 2f - 1f
            val length = kotlin.math.sqrt(1f + u * u + v * v)
            val up = when (face) {
                2 -> 1f / length
                3 -> -1f / length
                else -> -v / length
            }
            val value = (60 + 180 * (up + 1f) / 2f).toInt().coerceIn(0, 255).toByte()
            pixels.put(value).put(value).put(value).put(255.toByte())
        }
        pixels.flip()
        val texture = Texture.Builder()
            .width(size)
            .height(size)
            .levels(1)
            .sampler(Texture.Sampler.SAMPLER_CUBEMAP)
            .format(Texture.InternalFormat.RGBA8)
            .build(engine)
        texture.setImage(
            engine, 0, 0, 0, 0, size, size, 6,
            Texture.PixelBufferDescriptor(pixels, Texture.Format.RGBA, Texture.Type.UBYTE))
        return texture
    }

    private fun load() {
        val data = runCatching {
            val key = FlutterInjector.instance().flutterLoader()
                .getLookupKeyForAsset("assets/models/fps_pistol.glb")
            context.assets.open(key).use { it.readBytes() }
        }.getOrNull() ?: return
        val buffer = ByteBuffer.allocateDirect(data.size)
        buffer.put(data)
        buffer.flip()
        val loaded = loader.createAsset(buffer)
        if (loaded == null) {
            Log.e("WeaponView", "Could not read fps_pistol.glb")
            return
        }
        resources.loadResources(loaded)
        val animator = loaded.instance.animator
        for (i in 0 until animator.animationCount) clips[animator.getAnimationName(i)] = i
        loaded.releaseSourceData()
        // moving arms must never be cut away because of their resting bounds
        val renderables = engine.renderableManager
        for (entity in loaded.entities) {
            val instance = renderables.getInstance(entity)
            if (instance != 0) renderables.setCulling(instance, false)
        }
        scene.addEntities(loaded.entities)
        asset = loaded
    }

    override fun doFrame(frameTimeNanos: Long) {
        Choreographer.getInstance().postFrameCallback(this)
        val dt = if (lastFrame == 0L) 0f else ((frameTimeNanos - lastFrame) / 1e9f).coerceIn(0f, 0.05f)
        lastFrame = frameTimeNanos
        animate(frameTimeNanos, dt)
        val chain = swapChain ?: return
        if (uiHelper.isReadyToRender && renderer.beginFrame(chain, frameTimeNanos)) {
            renderer.render(view)
            renderer.endFrame()
        }
    }

    private fun animate(now: Long, dt: Float) {
        val model = asset ?: return
        val animator = model.instance.animator
        var seconds = ((System.nanoTime() - clipStart) / 1e9f).coerceAtLeast(0f)
        var index = clips[clip]
        if (clip != "idle" && (index == null || seconds >= animator.getAnimationDuration(index))) {
            clip = "idle"
        }
        if (clip == "idle") {
            seconds = 0f
            index = clips["idle"]
        }
        if (index != null) {
            animator.applyAnimation(index, seconds)
            animator.updateBoneMatrices()
        }

        // a short warm light on the gun and gloves while the muzzle flashes
        val lights = engine.lightManager
        lights.setIntensity(
            lights.getInstance(flash), if (clip == "fire" && seconds < 0.07f) 45000f else 0f)
        // brighter or darker with the room, when ARCore can tell
        val room = ModelRenderer.roomLight
        lights.setIntensity(lights.getInstance(sun), 55000f * room)
        ambient.intensity = 24000f * room

        val ease = 1f - exp(-10f * dt)
        swayX += (turnX - swayX) * ease
        swayY += (turnY - swayY) * ease
        val breath = sin(now / 1e9 * 1.7).toFloat()
        Matrix.setIdentityM(rootMatrix, 0)
        Matrix.translateM(rootMatrix, 0, swayX, swayY + 0.18f * breath, 0f)
        val transforms = engine.transformManager
        transforms.setTransform(transforms.getInstance(model.root), rootMatrix)
    }

    override fun onSensorChanged(event: SensorEvent) {
        @Suppress("DEPRECATION")
        val rotation = (context.getSystemService(Context.WINDOW_SERVICE) as WindowManager)
            .defaultDisplay.rotation
        val side = if (rotation == Surface.ROTATION_270) -1f else 1f
        // the weapon view looks along +Z, so screen right is -X
        turnX = (-event.values[0] * side * 0.9f).coerceIn(-1.8f, 1.8f)
        turnY = (event.values[1] * side * 0.9f).coerceIn(-1.5f, 1.5f)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    override fun getView(): View = textureView

    override fun dispose() {
        Choreographer.getInstance().removeFrameCallback(this)
        sensors.unregisterListener(this)
        channel.setMethodCallHandler(null)
        uiHelper.detach()
        asset?.let {
            scene.removeEntities(it.entities)
            loader.destroyAsset(it)
        }
        asset = null
        resources.destroy()
        loader.destroy()
        materials.destroyMaterials()
        materials.destroy()
        engine.destroyRenderer(renderer)
        engine.destroyView(view)
        engine.destroyScene(scene)
        engine.destroyColorGrading(grading)
        engine.destroyIndirectLight(ambient)
        engine.destroyTexture(sky)
        engine.destroyCameraComponent(cameraEntity)
        for (entity in intArrayOf(sun, flash)) engine.destroyEntity(entity)
        for (entity in intArrayOf(sun, flash, cameraEntity)) EntityManager.get().destroy(entity)
        engine.destroy()
    }
}
