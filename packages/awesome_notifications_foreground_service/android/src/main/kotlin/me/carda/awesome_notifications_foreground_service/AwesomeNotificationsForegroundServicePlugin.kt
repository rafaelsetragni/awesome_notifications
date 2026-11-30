package me.carda.awesome_notifications_foreground_service

import io.flutter.embedding.engine.plugins.FlutterPlugin
import me.carda.android_awn_core.AwesomeMethodHandlerRegistry
import me.carda.android_awn_core.CancelInterceptorRegistry

/**
 * Foreground service plugin (Android): answers the AndroidForegroundService
 * methods through the core's channel.
 */
class AwesomeNotificationsForegroundServicePlugin : FlutterPlugin {
    private var methodHandler: ForegroundMethodHandler? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        install()
        methodHandler = ForegroundMethodHandler(ForegroundStarter(binding.applicationContext)).also {
            AwesomeMethodHandlerRegistry.register(it)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodHandler?.let { AwesomeMethodHandlerRegistry.unregister(it) }
        methodHandler = null
    }

    companion object {
        /** Once per process: the registry ignores the same interceptor. */
        fun install() = CancelInterceptorRegistry.register(ForegroundActionInterceptor)
    }
}
