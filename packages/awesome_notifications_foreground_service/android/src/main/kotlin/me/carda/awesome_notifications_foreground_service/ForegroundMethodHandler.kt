package me.carda.awesome_notifications_foreground_service

import me.carda.android_awn_core.AwesomeMethodHandler
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.MapUtils
import me.carda.awesome_notifications.core.services.ForegroundService

/** Answers `startForeground` and `stopForeground` (0.12.1 `AwesomeNotificationsPlugin`). */
internal class ForegroundMethodHandler(private val starter: ForegroundStarter) : AwesomeMethodHandler {

    override fun handle(method: String, arguments: Any?, result: (Any?) -> Unit): Boolean =
        handle(method, arguments, result) { _, _, _ -> result(null) }

    override fun handle(
        method: String,
        arguments: Any?,
        result: (Any?) -> Unit,
        error: (code: String, message: String?, details: Any?) -> Unit
    ): Boolean {
        when (method) {
            ForegroundKeys.METHOD_START -> start(arguments) { failure ->
                if (failure == null) result(null)
                else error(failure.code, failure.message, failure.details)
            }
            ForegroundKeys.METHOD_STOP -> {
                MapUtils.getInstance().getInt((arguments as? Map<*, *>)?.get(ForegroundKeys.ID))
                    ?.let { ForegroundService.stop(it) }
                result(null)
            }
            else -> return false
        }
        return true
    }

    @Suppress("UNCHECKED_CAST")
    private fun start(arguments: Any?, answer: (ForegroundFailure?) -> Unit) {
        val args = arguments as? Map<*, *> ?: return answer(
            ForegroundFailure(
                Definitions.CODE_MISSING_ARGUMENTS, "Arguments are missing",
                Definitions.DETAILED_REQUIRED_ARGUMENTS))
        val model = args[ForegroundKeys.MODEL] as? Map<String, Any?> ?: return answer(
            invalid("Foreground notification is invalid", ".notificationModel"))
        val mode = ForegroundStartMode.from(args[ForegroundKeys.START_MODE]) ?: return answer(
            invalid("Foreground start type is required", ".foreground.startType"))
        val type = ForegroundServiceType.from(args[ForegroundKeys.SERVICE_TYPE]) ?: return answer(
            invalid("foregroundServiceType is required", ".foreground.serviceType"))
        starter.start(model, mode, type, answer)
    }

    private fun invalid(message: String, details: String) = ForegroundFailure(
        Definitions.CODE_INVALID_ARGUMENTS, message, Definitions.DETAILED_INVALID_ARGUMENTS + details)
}
