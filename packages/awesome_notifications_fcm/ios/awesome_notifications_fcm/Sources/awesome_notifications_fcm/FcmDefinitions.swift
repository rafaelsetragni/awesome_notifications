import Foundation

/// Wire constants for the FCM decorator. Keep in sync with the Dart
/// `fcm_definitions.dart` and the Android `FcmDefinitions.kt`.
enum FcmDefinitions {
    static let CHANNEL_FLUTTER_PLUGIN = "awesome_notifications_fcm"
    static let DART_FCM_REVERSE_CHANNEL = "AWFcmReverse"

    // UserDefaults store for the registered background callback handles + flags.
    static let SHARED_FCM_DEFAULTS = "awn_fcm_defaults"

    // Initialization payload keys (Dart -> native).
    static let DEBUG_MODE = "debug"
    static let DART_BG_HANDLE = "fcmDartBGHandle"
    static let TOKEN_HANDLE = "tokenHandle"
    static let SILENT_HANDLE = "fcmSilentHandle"

    static let NOTIFICATION_TOPIC = "topic"

    // Channel methods invoked Dart -> native.
    static let CHANNEL_METHOD_INITIALIZE = "initialize"
    static let CHANNEL_METHOD_IS_FCM_AVAILABLE = "isFirebaseAvailable"
    static let CHANNEL_METHOD_GET_FCM_TOKEN = "getFirebaseToken"
    static let CHANNEL_METHOD_SUBSCRIBE_TOPIC = "subscribeTopic"
    static let CHANNEL_METHOD_UNSUBSCRIBE_TOPIC = "unsubscribeTopic"
    static let CHANNEL_METHOD_DELETE_TOKEN = "deleteToken"
    static let CHANNEL_METHOD_PUSH_NEXT_DATA = "pushNext"

    // Channel methods invoked native -> Dart.
    static let CHANNEL_METHOD_NEW_FCM_TOKEN = "newFcmToken"
    static let CHANNEL_METHOD_NEW_NATIVE_TOKEN = "newNativeToken"
    static let CHANNEL_METHOD_SILENT_CALLBACK = "silentCallbackReference"

    // Top-level notification payload sections embedded in the push userInfo.
    static let MODEL_CONTENT = "content"
    static let MODEL_BUTTONS = "actionButtons"
    static let MODEL_SCHEDULE = "schedule"
    static let MODEL_LOCALIZATIONS = "localizations"
    /// The chat block (awesome_notifications_chat).
    static let MODEL_CONVERSATION = "conversation"
    /// The call block (awesome_notifications_calls), read on Android only.
    static let MODEL_CALL = "call"
    static let MODEL_ANDROID = "Android"
    static let MODEL_IOS = "iOS"

    static let FLAG_IS_SILENT_DATA = "isSilentData"

    /// 0.12.1's error of a failed token request.
    static let CODE_FCM_EXCEPTION = "FCM_EXCEPTION"
    static let DETAILED_FCM_TOKEN_EXCEPTION = "awesomeFcmException.FcmException.request.token"

    // Apple push envelope keys.
    static let APS = "aps"
    /// The id FCM gives every message (in the push's userInfo).
    static let GCM_MESSAGE_ID = "gcm.message_id"
    /// FCM's own keys in the push's userInfo: `gcm.*`, `google.c.*` and
    /// `fcm_options`. The Android SDK strips them from the message data, so
    /// they are left out of the payload here too.
    static let FCM_KEY_PREFIXES = ["gcm.", "google."]
    static let FCM_OPTIONS = "fcm_options"

    /// Whether [key] belongs to the push transport (APNs / FCM), not the sender's data.
    static func isTransportKey(_ key: String) -> Bool {
        key == APS || key == FCM_OPTIONS || FCM_KEY_PREFIXES.contains(where: { key.hasPrefix($0) })
    }
    static let APS_ALERT = "alert"
    static let APS_TITLE = "title"
    static let APS_BODY = "body"
    static let APS_CONTENT_AVAILABLE = "content-available"
    static let APS_MUTABLE_CONTENT = "mutable-content"
}
