package me.carda.android_awn_core

import android.content.Context

/**
 * What 0.12.1 checked before creating a notification
 * (`AwesomeNotifications.createNotification` and the models' `validate`), with
 * its codes, messages and detailed codes.
 */
object NotificationValidator {

    /** The failure of creating [model], or null when it can be created. */
    @Suppress("UNCHECKED_CAST")
    fun failureOf(context: Context, model: Map<String, Any?>): BuildOutcome.Failed? {
        if (!PermissionManager.areNotificationsGloballyAllowed(context)) {
            return BuildOutcome.Failed(
                Definitions.CODE_INSUFFICIENT_PERMISSIONS,
                "Notifications are disabled",
                "${Definitions.DETAILED_INSUFFICIENT_PERMISSIONS}.global")
        }
        modelFailureOf(context, model)?.let { return it }
        val key = (model[Definitions.NOTIFICATION_CONTENT] as Map<String, Any?>)[
            Definitions.NOTIFICATION_CHANNEL_KEY] as String
        // A schedule on a disabled channel has its own error, in the scheduler.
        val scheduled = !(model["schedule"] as? Map<*, *>).isNullOrEmpty()
        if (!scheduled && !ChannelManager.isEnabled(context, key)) {
            return BuildOutcome.Failed(
                Definitions.CODE_INSUFFICIENT_PERMISSIONS,
                "Channel '$key' is disabled",
                "${Definitions.DETAILED_INSUFFICIENT_PERMISSIONS}.channel.disabled.$key")
        }
        return null
    }

    /**
     * The models' own checks (0.12.1 `NotificationModel.validate`), without the
     * permission and channel-enabled ones: the failure of [model], or null.
     */
    @Suppress("UNCHECKED_CAST")
    fun modelFailureOf(context: Context, model: Map<String, Any?>): BuildOutcome.Failed? {
        val content = model[Definitions.NOTIFICATION_CONTENT] as? Map<String, Any?>
            ?: return invalid("Notification content is invalid",
                "${Definitions.DETAILED_REQUIRED_ARGUMENTS}.notificationModel.data")
        if (MapUtils.getInstance().getInt(content[Definitions.NOTIFICATION_ID]) == null) {
            return BuildOutcome.Failed(
                Definitions.CODE_MISSING_ARGUMENTS,
                "Notification id is required",
                "${Definitions.DETAILED_REQUIRED_ARGUMENTS}.notificationContent.id")
        }
        val key = content[Definitions.NOTIFICATION_CHANNEL_KEY] as? String
        if (!ChannelManager.exists(context, key)) {
            return invalid("Notification channel '$key' does not exist.",
                "${Definitions.DETAILED_INVALID_ARGUMENTS}.notificationContent.$key")
        }
        val buttons = model[Definitions.NOTIFICATION_BUTTONS] as? List<Map<String, Any?>> ?: emptyList()
        for (button in buttons) {
            if ((button[Definitions.NOTIFICATION_BUTTON_KEY] as? String).isNullOrEmpty())
                return missing("Button key is required", "button.actionKey")
            if ((button[Definitions.NOTIFICATION_BUTTON_LABEL] as? String).isNullOrEmpty())
                return missing("Button label is required", "button.label")
        }
        return null
    }

    private fun invalid(message: String, details: String) =
        BuildOutcome.Failed(Definitions.CODE_INVALID_ARGUMENTS, message, details)

    private fun missing(message: String, field: String) =
        BuildOutcome.Failed(
            Definitions.CODE_MISSING_ARGUMENTS, message,
            "${Definitions.DETAILED_INVALID_ARGUMENTS}.$field")
}
