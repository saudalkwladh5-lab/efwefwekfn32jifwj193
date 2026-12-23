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
import kotlin.math.hypot
import kotlin.math.sqrt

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

    // walking: every detected step moves the viewer forward
    private val cameraToWorld = FloatArray(16).also { Matrix.setIdentityM(it, 0) }
    private var targetX = 0f
    private var targetZ = 0f
    private var x = 0f
    private var z = 0f
    private var gravity = SensorManager.GRAVITY_EARTH
    private var bounce = 0f
    private var armed = true
    private var lastStep = 0L
    private var waiting = 0L // a step waiting for the camera's verdict
    // (time, picture growth) reported by the camera
    private val zooms = ArrayDeque<Pair<Long, Double>>()

    // the ground: 1.4 m below the phone and 2.2 m ahead of where it first pointed
    private val ground = FloatArray(16).also {
        Matrix.setIdentityM(it, 0)
        Matrix.translateM(it, 0, 0f, -1.4f, -2.2f)
    }

    init {
        models.attachTextureView(textureView)
        updateCamera()
        sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let {
            sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
        }
        // touching the screen returns to the starting spot
        textureView.setOnClickListener {
            targetX = 0f
            targetZ = 0f
        }
        // without a gyroscope fall back to the compass; with neither the view stays still
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
            ?: sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            ?: sensors.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR)
        if (sensor != null) sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)

        channel.setMethodCallHandler { call, result ->
            if (call.method == "zoom") {
                val now = System.nanoTime()
                zooms.addLast(now to (call.argument<Double>("k") ?: 0.0))
                while (zooms.isNotEmpty() && now - zooms.first().first > 2_000_000_000L) {
                    zooms.removeFirst()
                }
                result.success(null)
                return@setMethodCallHandler
            }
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
                // where the phone is and where it points, measured like the drones
                "aim" -> result.success(
                    doubleArrayOf(
                        x.toDouble(), 1.4, z + 2.2,
                        -cameraToWorld[8].toDouble(),
                        -cameraToWorld[9].toDouble(),
                        -cameraToWorld[10].toDouble()
                    )
                )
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
        val grow = 0.6f * (0.85f + 0.3f * height)
        val shadow = FloatArray(16)
        Matrix.translateM(shadow, 0, ground, 0, node[12], 0.003f, node[14])
        Matrix.rotateM(shadow, 0, heading, 0f, 1f, 0f)
        Matrix.scaleM(shadow, 0, grow, 1f, grow)
        models.updateShadow(name, shadow, (0.8f - 0.3f * height).coerceIn(0.2f, 0.75f))
    }

    private fun updateCamera() {
        val moved = cameraToWorld.clone()
        moved[12] = x
        moved[14] = z
        val view = FloatArray(16)
        Matrix.invertM(view, 0, moved, 0)
        val width = textureView.width
        val height = textureView.height
        val aspect = if (width > 0 && height > 0) width.toFloat() / height else 16f / 9f
        val projection = FloatArray(16)
        Matrix.perspectiveM(projection, 0, 50f, aspect, 0.1f, 100f)
        models.updateCamera(view, projection)
    }

    // a step is one bump in the strength of the acceleration
    private fun walk(event: SensorEvent) {
        val (ax, ay, az) = event.values
        val strength = sqrt(ax * ax + ay * ay + az * az)
        gravity += 0.05f * (strength - gravity)
        bounce += 0.3f * (strength - gravity - bounce)
        val now = System.nanoTime()
        if (kotlin.math.abs(strength - gravity) > 6f) {
            waiting = 0L // violent shaking is never a step
            lastStep = now
        }
        if (armed && bounce > 1.1f && now - lastStep > 350_000_000L) {
            armed = false
            lastStep = now
            waiting = now
        } else if (bounce < 0.3f) {
            armed = true
        }
        // 0.3 s after a step, the camera says which way it went, if any
        if (waiting != 0L && now - waiting > 300_000_000L) {
            val growth = zooms.filter { it.first > waiting - 300_000_000L }.sumOf { it.second }
            if (growth > 0.04) move(0.5f) else if (growth < -0.04) move(-0.5f)
            waiting = 0L
        }
        // glide instead of jumping
        x += 0.08f * (targetX - x)
        z += 0.08f * (targetZ - z)
        updateCamera()
    }

    // metres along where the camera points, kept level; negative goes back
    private fun move(metres: Float) {
        val fx = -cameraToWorld[8]
        val fz = -cameraToWorld[10]
        val length = hypot(fx, fz)
        if (length <= 0.3f) return
        targetX += metres * fx / length
        targetZ += metres * fz / length
        // stay inside a 4 m circle around the start
        val far = hypot(targetX, targetZ)
        if (far > 4f) {
            targetX *= 4f / far
            targetZ *= 4f / far
        }
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_ACCELEROMETER) {
            walk(event)
            return
        }
        val device = FloatArray(16)
        SensorManager.getRotationMatrixFromVector(device, event.values)
        @Suppress("DEPRECATION")
        val rotation = (context.getSystemService(Context.WINDOW_SERVICE) as WindowManager)
            .defaultDisplay.rotation
        val (axisX, axisY) = when (rotation) {
            Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
            Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
            Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
            else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
        }
        val screen = FloatArray(16)
        SensorManager.remapCoordinateSystem(device, axisX, axisY, screen)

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
        Matrix.multiplyMM(cameraToWorld, 0, turn, 0, camera, 0)
        updateCamera()
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    override fun getView(): View = textureView

    override fun dispose() {
        sensors.unregisterListener(this)
        channel.setMethodCallHandler(null)
        models.destroy()
    }
}
