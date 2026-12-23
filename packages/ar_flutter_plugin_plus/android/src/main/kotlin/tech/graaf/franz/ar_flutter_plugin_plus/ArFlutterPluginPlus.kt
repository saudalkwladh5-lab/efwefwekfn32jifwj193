package tech.graaf.franz.ar_flutter_plugin_plus

import android.app.Activity
import androidx.annotation.NonNull
import com.google.ar.core.ArCoreApk
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

/** ArFlutterPluginPlus */
class ArFlutterPluginPlus : FlutterPlugin, MethodCallHandler, ActivityAware {
  /// The MethodChannel that will the communication between Flutter and native Android
  ///
  /// This local reference serves to register the plugin with the Flutter Engine and unregister it
  /// when the Flutter Engine is detached from the Activity
  private lateinit var channel: MethodChannel
  private lateinit var flutterPluginBinding: FlutterPlugin.FlutterPluginBinding
  private var activity: Activity? = null

  override fun onAttachedToEngine(
      @NonNull flutterPluginBinding: FlutterPlugin.FlutterPluginBinding
  ) {
    channel = MethodChannel(flutterPluginBinding.binaryMessenger, "ar_flutter_plugin_plus")
    channel.setMethodCallHandler(this)

    this.flutterPluginBinding = flutterPluginBinding
  }

  override fun onMethodCall(@NonNull call: MethodCall, @NonNull result: Result) {
    if (call.method == "prepareAr") {
      prepareAr(call.argument<Boolean>("ask") ?: true, result)
    } else if (call.method == "getPlatformVersion") {
      result.success("Android ${android.os.Build.VERSION.RELEASE}")
    } else {
      result.notImplemented()
    }
  }

  // "ar": ARCore ready, "installing": its install screen is open, "none": use the fallback
  private fun prepareAr(ask: Boolean, result: Result) {
    val current = activity
    if (current == null) {
      result.success("none")
      return
    }
    ArCoreApk.getInstance().checkAvailabilityAsync(current) { availability ->
      val answer =
          if (!availability.isSupported) {
            "none"
          } else {
            try {
              val status = ArCoreApk.getInstance().requestInstall(current, ask)
              if (status == ArCoreApk.InstallStatus.INSTALLED) "ar" else "installing"
            } catch (e: Exception) {
              "none"
            }
          }
      result.success(answer)
    }
  }

  override fun onDetachedFromEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
    channel.setMethodCallHandler(null)
  }

  override fun onDetachedFromActivity() {
    channel.setMethodCallHandler(null)
  }

  override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
    onAttachedToActivity(binding)
  }

  override fun onAttachedToActivity(binding: ActivityPluginBinding) {
    activity = binding.activity
    this.flutterPluginBinding.platformViewRegistry.registerViewFactory(
        "phantom_sensor_view", SensorViewFactory(flutterPluginBinding.binaryMessenger))
    this.flutterPluginBinding.platformViewRegistry.registerViewFactory(
        "ar_flutter_plugin_plus", AndroidARViewFactory(binding.activity, flutterPluginBinding.binaryMessenger))
  }

  override fun onDetachedFromActivityForConfigChanges() {
    onDetachedFromActivity()
  }
}
