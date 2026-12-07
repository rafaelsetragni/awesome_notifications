import Foundation

/// The keys of an Airship push on iOS (the APNs payload Airship sends) and the
/// awesome sections a push may carry.
public enum AirshipDefinitions {
    // Airship's own keys.
    /// The send id: Airship marks every push it sends with it.
    public static let SEND_ID = "_"
    public static let METADATA = "com.urbanairship.metadata"
    public static let MEDIA_ATTACHMENT = "com.urbanairship.media_attachment"
    /// The actions of each button, by button id.
    public static let INTERACTIVE_ACTIONS = "com.urbanairship.interactive_actions"

    // APNs.
    public static let APS = "aps"
    public static let APS_ALERT = "alert"
    public static let APS_TITLE = "title"
    public static let APS_SUBTITLE = "subtitle"
    public static let APS_BODY = "body"
    public static let APS_BADGE = "badge"
    public static let APS_SOUND = "sound"
    public static let APS_SOUND_NAME = "name"
    public static let APS_CATEGORY = "category"
    public static let APS_THREAD_ID = "thread-id"
    public static let APS_INTERRUPTION_LEVEL = "interruption-level"
    public static let TIME_SENSITIVE = "time-sensitive"
    public static let DEFAULT_SOUND = "default"

    // The awesome sections, whole (objects or JSON strings) or dot-flattened.
    public static let MODEL_CONTENT = "content"
    public static let MODEL_SCHEDULE = "schedule"
    public static let MODEL_BUTTONS = "actionButtons"
    public static let MODEL_LOCALIZATIONS = "localizations"
    public static let MODEL_CONVERSATION = "conversation"
    public static let MODEL_CALL = "call"
    public static let MODEL_ANDROID = "android"
    public static let MODEL_IOS = "ios"

    /// The sections a push may carry, besides the platform overrides.
    static let SECTIONS = [
        MODEL_CONTENT, MODEL_SCHEDULE, MODEL_BUTTONS, MODEL_LOCALIZATIONS,
        MODEL_CONVERSATION, MODEL_CALL
    ]

    /// The core's summary (its Definitions has no constant for it).
    public static let SUMMARY = "summary"

    /// Your server's key of a push, for idempotency.
    public static let IDEMPOTENCY_KEY = "idempotencyKey"
}
