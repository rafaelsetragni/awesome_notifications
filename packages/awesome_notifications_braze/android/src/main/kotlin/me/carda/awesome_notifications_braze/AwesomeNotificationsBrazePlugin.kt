package me.carda.awesome_notifications_braze

import android.content.Context
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import me.carda.awesome_notifications_braze.BrazeDefinitions as Defs

/**
 * The Flutter side of the bridge on Android: the default channel. The pushes
 * and the actions on them never need Dart (see [AwnBrazeNotificationFactory]
 * and [BrazeTapDecorator]).
 */
class AwesomeNotificationsBrazePlugin : FlutterPlugin, MethodCallHandler {

    private var channel: MethodChannel? = null
    private lateinit var context: Context

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        AwnBrazeInitProvider.install()
        channel = MethodChannel(binding.binaryMessenger, Defs.CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        try {
            when (call.method) {
                Defs.METHOD_INITIALIZE -> {
                    BrazeStore(context).defaultChannelKey = call.argument<String>(Defs.ARG_DEFAULT_CHANNEL_KEY)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            Log.e(Defs.TAG, "${call.method} failed", error)
            result.error("INTERNAL_ERROR", error.message, null)
        }
    }
}
