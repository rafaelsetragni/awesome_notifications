package me.carda.awesome_notifications_airship

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

/**
 * The Flutter side of the package on Android. The work happens natively,
 * without Flutter (Airship's provider and the core's engine); Dart only asks
 * whether it is active.
 */
class AwesomeNotificationsAirshipPlugin : FlutterPlugin, MethodCallHandler {

    private var channel: MethodChannel? = null
    internal var sdk: AirshipSdk = AirshipSdk.Default

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Normally started with the process (AwnAirshipInitializer).
        AwesomeAirship.startReporting(binding.applicationContext)
        channel = MethodChannel(binding.binaryMessenger, AirshipDefinitions.CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            AirshipDefinitions.METHOD_IS_ACTIVE -> result.success(
                try {
                    AwesomeAirship.isActive(sdk)
                } catch (_: Exception) {
                    false
                }
            )
            else -> result.notImplemented()
        }
    }
}
