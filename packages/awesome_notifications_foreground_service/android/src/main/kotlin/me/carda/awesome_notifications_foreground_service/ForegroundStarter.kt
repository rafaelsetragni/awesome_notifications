package me.carda.awesome_notifications_foreground_service

import android.content.Context
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import me.carda.android_awn_core.AppLifeCycle
import me.carda.android_awn_core.BuildOutcome
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.NotificationBuilder
import me.carda.android_awn_core.NotificationBuilderRegistry
import me.carda.android_awn_core.NotificationValidator
import me.carda.awesome_notifications.core.services.ForegroundService

/**
 * Builds the notification before starting the service: Android ends the app when
 * a started service doesn't show its notification in a few seconds, so an invalid
 * request is refused here and never reaches it (0.12.1 crashed), and the images
 * are loaded out of that time.
 */
internal class ForegroundStarter(
    private val context: Context,
    private val executor: Executor = Executors.newSingleThreadExecutor()
) {
    private val builder = NotificationBuilder.getNewBuilder()
    private val mainHandler = Handler(Looper.getMainLooper())

    fun start(
        model: Map<String, Any?>,
        startMode: ForegroundStartMode,
        serviceType: ForegroundServiceType,
        answer: (ForegroundFailure?) -> Unit
    ) {
        executor.execute {
            val request = try {
                prepare(model, startMode, serviceType, answer)
            } catch (e: Exception) {
                mainHandler.post { answer(unexpected(e)) }
                return@execute
            }
            mainHandler.post {
                request.fold({ answer(it) }) { ForegroundService.start(context, it) }
            }
        }
    }

    /** The request to show, built as any notification (through the decorators). */
    private fun prepare(
        rawModel: Map<String, Any?>,
        startMode: ForegroundStartMode,
        serviceType: ForegroundServiceType,
        answer: (ForegroundFailure?) -> Unit
    ): Prepared {
        val model = rawModel - ForegroundKeys.SCHEDULE
        NotificationValidator.modelFailureOf(context, model)?.let {
            return Prepared.Refused(ForegroundFailure(it.code, it.message, it.details))
        }
        if (!ForegroundService.declares(context, serviceType)) {
            return refused(
                "The type ${serviceType.name} isn't in the android:foregroundServiceType of " +
                    "ForegroundService in your AndroidManifest.xml", ".foreground.serviceType")
        }
        val outcome = NotificationBuilderRegistry.makeBuilder().build(context, stamped(model))
        return when (outcome) {
            is BuildOutcome.Post -> Prepared.Ready(
                ForegroundRequest(
                    outcome.id, outcome.notification, outcome.model, startMode, serviceType, answer))
            is BuildOutcome.Failed ->
                Prepared.Refused(ForegroundFailure(outcome.code, outcome.message, outcome.details))
            is BuildOutcome.Hidden ->
                if (!outcome.displayed) refused(
                    "A foreground service requires at least the title or body", ".foreground.intent")
                else refused(
                    "A foreground service requires its notification to be displayed",
                    ".foreground.display")
            else -> refused("Foreground notification is invalid", ".notificationModel")
        }
    }

    /** The creation, with the source that tells a foreground service's notification. */
    private fun stamped(model: Map<String, Any?>): Map<String, Any?> {
        val created = builder.stampCreatedLifecycle(model, AppLifeCycle.current(context))
        return created + (Definitions.NOTIFICATION_CONTENT to
            builder.contentMap(created) +
            (Definitions.NOTIFICATION_CREATED_SOURCE to ForegroundKeys.SOURCE))
    }

    private fun refused(message: String, details: String) = Prepared.Refused(
        ForegroundFailure(
            Definitions.CODE_INVALID_ARGUMENTS, message,
            Definitions.DETAILED_INVALID_ARGUMENTS + details))

    private sealed class Prepared {
        data class Ready(val request: ForegroundRequest) : Prepared()
        data class Refused(val failure: ForegroundFailure) : Prepared()

        fun fold(refused: (ForegroundFailure) -> Unit, ready: (ForegroundRequest) -> Unit) =
            when (this) {
                is Ready -> ready(request)
                is Refused -> refused(failure)
            }
    }

    companion object {
        fun unexpected(e: Exception) = ForegroundFailure(
            Definitions.CODE_NOTIFICATION_THREAD_EXCEPTION,
            e.localizedMessage ?: e.javaClass.simpleName,
            Definitions.DETAILED_UNEXPECTED_ERROR)
    }
}
