package tech.graaf.franz.ar_flutter_plugin_plus

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.opengl.Matrix
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.view.WindowManager
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import kotlin.math.atan2

class SensorViewFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView =
        SensorView(context!!, messenger, viewId)
}

// PHANTOM AR without ARCore: the same Filament models, turned by the motion sensors.
// The camera picture behind this view is drawn by Flutter.
private class SensorView(
    private val context: Context,
    messenger: BinaryMessenger,
    viewId: Int
) : PlatformView, SensorEventListener {
    private val textureView = TextureView(context).apply { isOpaque = false }
    private val models = ModelRenderer()
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val channel = MethodChannel(messenger, "phantom_sensor_$viewId")
    private var startYaw: Float? = null

    // the ground: 1.4 m below the phone and 2.2 m ahead of where it first pointed
    private val ground = FloatArray(16).also {
        Matrix.setIdentityM(it, 0)
        Matrix.translateM(it, 0, 0f, -1.4f, -2.2f)
    }

    init {
        models.attachTextureView(textureView)
        val level = FloatArray(16).also { Matrix.setIdentityM(it, 0) }
        updateCamera(level)
        // without a gyroscope fall back to the compass; with neither the view stays still
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
            ?: sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            ?: sensors.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR)
        if (sensor != null) sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)

        channel.setMethodCallHandler { call, result ->
            val name = call.argument<String>("name")
            if (name == null) {
                result.success(false)
                return@setMethodCallHandler
            }
            when (call.method) {
                "add" -> {
                    val model = call.argument<String>("asset")?.let { read(it) }
                    if (model != null) {
                        models.loadGlb(name, model)
                        read("assets/shadows/$name.glb")?.let { models.loadShadow(name, it) }
                    }
                    result.success(model != null)
                }
                "move" -> {
                    call.argument<DoubleArray>("m")?.let { move(name, it) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun read(asset: String): ByteArray? = runCatching {
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
        context.assets.open(key).use { it.readBytes() }
    }.getOrNull()

    private fun move(name: String, values: DoubleArray) {
        val node = FloatArray(16) { values[it].toFloat() }
        val world = FloatArray(16)
        Matrix.multiplyMM(world, 0, ground, 0, node, 0)
        // same model scale as the ARCore view
        Matrix.scaleM(world, 0, 0.4f, 0.4f, 0.4f)
        models.updateTransform(name, world)

        val height = node[13]
        val heading = Math.toDegrees(atan2(node[8], node[10]).toDouble()).toFloat()
        val grow = 0.85f + 0.3f * height
        val shadow = FloatArray(16)
        Matrix.translateM(shadow, 0, ground, 0, node[12], 0.003f, node[14])
        Matrix.rotateM(shadow, 0, heading, 0f, 1f, 0f)
        Matrix.scaleM(shadow, 0, grow, 1f, grow)
        models.updateShadow(name, shadow, (0.8f - 0.3f * height).coerceIn(0.2f, 0.75f))
    }

    private fun updateCamera(cameraToWorld: FloatArray) {
        val view = FloatArray(16)
        Matrix.invertM(view, 0, cameraToWorld, 0)
        val width = textureView.width
        val height = textureView.height
        val aspect = if (width > 0 && height > 0) width.toFloat() / height else 16f / 9f
        val projection = FloatArray(16)
        Matrix.perspectiveM(projection, 0, 50f, aspect, 0.1f, 100f)
        models.updateCamera(view, projection)
    }

    override fun onSensorChanged(event: SensorEvent) {
        val device = FloatArray(16)
        SensorManager.getRotationMatrixFromVector(device, event.values)
        @Suppress("DEPRECATION")
        val rotation = (context.getSystemService(Context.WINDOW_SERVICE) as WindowManager)
            .defaultDisplay.rotation
        val (x, y) = when (rotation) {
            Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
            Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
            Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
            else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
        }
        val screen = FloatArray(16)
        SensorManager.remapCoordinateSystem(device, x, y, screen)

        // Android world (Z up, row-major) to OpenGL world (Y up, column-major)
        val camera = FloatArray(16)
        for (c in 0 until 3) {
            camera[c * 4] = screen[c]
            camera[c * 4 + 1] = screen[8 + c]
            camera[c * 4 + 2] = -screen[4 + c]
        }
        camera[15] = 1f

        // the direction of the first reading becomes "forward"
        val yaw = startYaw
            ?: Math.toDegrees(atan2(camera[8], camera[10]).toDouble()).toFloat()
                .also { startYaw = it }
        val turn = FloatArray(16)
        Matrix.setRotateM(turn, 0, -yaw, 0f, 1f, 0f)
        val turned = FloatArray(16)
        Matrix.multiplyMM(turned, 0, turn, 0, camera, 0)
        updateCamera(turned)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    override fun getView(): View = textureView

    override fun dispose() {
        sensors.unregisterListener(this)
        channel.setMethodCallHandler(null)
        models.destroy()
    }
}
