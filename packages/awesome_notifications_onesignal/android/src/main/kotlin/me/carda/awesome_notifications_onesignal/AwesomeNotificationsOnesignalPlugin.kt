package me.carda.awesome_notifications_onesignal

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import me.carda.android_awn_core.CancelInterceptorRegistry
import me.carda.awesome_notifications_onesignal.OneSignalDefinitions as Defs

/**
 * The Flutter side of the package on Android: keeps the default channel for
 * the extension, and hands the taps on the core's notifications to the
 * OneSignal SDK ([OneSignalClickForwarder]). The pushes themselves never need
 * Flutter: [AwnOneSignalNotificationExtension] shows them.
 */
class AwesomeNotificationsOnesignalPlugin : FlutterPlugin, MethodCallHandler {

    private var channel: MethodChannel? = null
    private lateinit var store: OneSignalStore

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        store = OneSignalStore(context)
        // Before the activity attaches: the tap that launched the app is
        // handled by the core then.
        CancelInterceptorRegistry.register(clickForwarder)
        channel = MethodChannel(binding.binaryMessenger, Defs.CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            Defs.METHOD_INITIALIZE -> {
                store.defaultChannelKey = call.argument<String>(Defs.ARG_DEFAULT_CHANNEL_KEY)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        /** One for the process (every engine registers the same). */
        val clickForwarder = OneSignalClickForwarder(
            store = { OneSignalStore(it) },
            parser = OneSignalPushParser { false }
        )
    }
}
