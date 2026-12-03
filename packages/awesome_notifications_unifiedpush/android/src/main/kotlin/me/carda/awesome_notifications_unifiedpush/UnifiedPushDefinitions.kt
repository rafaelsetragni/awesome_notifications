package me.carda.awesome_notifications_unifiedpush

/** The method channel's names, shared with the Dart side of the package. */
object UnifiedPushDefinitions {
    const val CHANNEL = "awesome_notifications_unifiedpush"
    const val TAG = "AwnUnifiedPush"

    // Dart -> native
    const val METHOD_START = "start"
    const val METHOD_DISTRIBUTORS = "distributors"
    const val METHOD_REGISTER = "register"
    const val METHOD_UNREGISTER = "unregister"

    // Native -> Dart
    const val METHOD_NEW_ENDPOINT = "newEndpoint"
    const val METHOD_DATA = "data"
    const val METHOD_UNREGISTERED = "unregistered"

    const val ARG_VAPID = "vapid"
    const val ARG_DESCRIPTION = "description"
    const val ARG_DISTRIBUTOR = "distributor"
    const val ARG_BYTES = "message"
    const val ARG_SUCCESS = "success"
    const val ARG_REASON = "reason"

    /** The answers of `register`, as on Linux. */
    const val REGISTRATION_SUCCEEDED = "REGISTRATION_SUCCEEDED"
    const val REGISTRATION_FAILED = "REGISTRATION_FAILED"
    const val REASON_INTERNAL_ERROR = "INTERNAL_ERROR"
    const val REASON_NO_DISTRIBUTOR = "NO_DISTRIBUTOR"
    const val REASON_CHOOSE_DISTRIBUTOR = "CHOOSE_DISTRIBUTOR"

    /** How long `register` waits for the distributor's answer. */
    const val REGISTRATION_TIMEOUT_MS = 30_000L
}
