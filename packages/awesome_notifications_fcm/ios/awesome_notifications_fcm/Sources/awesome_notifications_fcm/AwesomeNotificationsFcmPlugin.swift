import Flutter
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseMessaging
import IosAwnCore

/// Flutter bridge for the FCM decorator (iOS). Owns the
/// `awesome_notifications_fcm` method channel and the Firebase token / topic
/// operations, forwards token refreshes and silent data to Dart, and turns
/// incoming pushes into core payloads displayed through the shared engine.
public class AwesomeNotificationsFcmPlugin: NSObject, FlutterPlugin {

    private var channel: FlutterMethodChannel?
    private var silentHandle: Int64 = 0
    private let parser = FcmMessageParser()
    /// FCM token and topic requests wait here for the APNs token.
    private let apnsGate = ApnsTokenGate()

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: FcmDefinitions.CHANNEL_FLUTTER_PLUGIN,
            binaryMessenger: registrar.messenger()
        )
        let instance = AwesomeNotificationsFcmPlugin()
        instance.channel = channel
        registrar.addMethodCallDelegate(instance, channel: channel)
        registrar.addApplicationDelegate(instance)
    }

    // MARK: - Method channel

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case FcmDefinitions.CHANNEL_METHOD_INITIALIZE:
            let args = call.arguments as? [String: Any] ?? [:]
            let debug = args[FcmDefinitions.DEBUG_MODE] as? Bool ?? false
            let bgHandle = (args[FcmDefinitions.DART_BG_HANDLE] as? NSNumber)?.int64Value
            silentHandle = (args[FcmDefinitions.SILENT_HANDLE] as? NSNumber)?.int64Value ?? 0
            FcmDefaultsManager.saveHandles(
                dartBackgroundHandle: bgHandle,
                silentCallbackHandle: silentHandle,
                debug: debug
            )
            becomeMessagingDelegate()
            DispatchQueue.main.async {
                UIApplication.shared.registerForRemoteNotifications()
            }
            deliverCurrentNativeToken()
            deliverCurrentToken()
            result(true)

        case FcmDefinitions.CHANNEL_METHOD_IS_FCM_AVAILABLE:
            result(FirebaseApp.app() != nil)

        case FcmDefinitions.CHANNEL_METHOD_GET_FCM_TOKEN:
            guard FirebaseApp.app() != nil else { result(""); return }
            let waits = apnsGate.whenReady(firebaseHasToken: Messaging.messaging().apnsToken != nil) { error in
                if let error = error {
                    // The APNs registration failed: no FCM token without it.
                    result(FlutterError(
                        code: FcmDefinitions.CODE_FCM_EXCEPTION,
                        message: error.localizedDescription,
                        details: FcmDefinitions.DETAILED_FCM_TOKEN_EXCEPTION))
                    return
                }
                Messaging.messaging().token { token, _ in result(token ?? "") }
            }
            // The system answers a registration with the APNs token or its error.
            if waits { UIApplication.shared.registerForRemoteNotifications() }

        case FcmDefinitions.CHANNEL_METHOD_SUBSCRIBE_TOPIC:
            guard let topic = (call.arguments as? [String: Any])?[FcmDefinitions.NOTIFICATION_TOPIC] as? String else {
                result(false); return
            }
            guard FirebaseApp.app() != nil else { result(false); return }
            // Firebase refuses topic operations without the APNs token.
            let waits = apnsGate.whenReady(firebaseHasToken: Messaging.messaging().apnsToken != nil) { error in
                guard error == nil else { result(false); return }
                Messaging.messaging().subscribe(toTopic: topic) { error in result(error == nil) }
            }
            if waits { UIApplication.shared.registerForRemoteNotifications() }

        case FcmDefinitions.CHANNEL_METHOD_UNSUBSCRIBE_TOPIC:
            guard let topic = (call.arguments as? [String: Any])?[FcmDefinitions.NOTIFICATION_TOPIC] as? String else {
                result(false); return
            }
            guard FirebaseApp.app() != nil else { result(false); return }
            // Firebase refuses topic operations without the APNs token.
            let waits = apnsGate.whenReady(firebaseHasToken: Messaging.messaging().apnsToken != nil) { error in
                guard error == nil else { result(false); return }
                Messaging.messaging().unsubscribe(fromTopic: topic) { error in result(error == nil) }
            }
            if waits { UIApplication.shared.registerForRemoteNotifications() }

        case FcmDefinitions.CHANNEL_METHOD_DELETE_TOKEN:
            guard FirebaseApp.app() != nil else { result(false); return }
            // Firebase needs the APNs token here too.
            let waits = apnsGate.whenReady(firebaseHasToken: Messaging.messaging().apnsToken != nil) { error in
                guard error == nil else { result(false); return }
                Messaging.messaging().deleteToken { error in result(error == nil) }
            }
            if waits { UIApplication.shared.registerForRemoteNotifications() }

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - Messaging delegate

    /// Firebase Messaging's delegate, shared with the one it replaces (e.g.
    /// firebase_messaging's), so both get every token.
    private lazy var messagingRelay = FcmMessagingRelay { [weak self] token in
        self?.didReceiveRegistrationToken(token)
    }
    private var observesTokenRefresh = false

    private func becomeMessagingDelegate() {
        let messaging = Messaging.messaging()
        // Set by key: the relay answers Firebase's callbacks by selector.
        messaging.setValue(messagingRelay.replacing(messaging.delegate), forKey: "delegate")
        guard !observesTokenRefresh else { return }
        observesTokenRefresh = true
        NotificationCenter.default.addObserver(
            forName: .MessagingRegistrationTokenRefreshed, object: nil, queue: nil
        ) { [weak self] notification in
            guard let self = self else { return }
            self.messagingRelay.tokenRefreshed(
                notification.object as? String, currentDelegate: Messaging.messaging().delegate)
        }
    }

    private func didReceiveRegistrationToken(_ fcmToken: String?) {
        FcmDefaultsManager.lastToken = fcmToken
        DispatchQueue.main.async { [weak self] in
            self?.channel?.invokeMethod(FcmDefinitions.CHANNEL_METHOD_NEW_FCM_TOKEN, arguments: fcmToken)
        }
    }

    // MARK: - Remote notifications (FlutterApplicationLifeCycleDelegate)

    public func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        // The token requests waiting for APNs get the error now.
        apnsGate.fail(error)
    }

    public func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        // Hand APNs to Firebase and surface the raw native token to Dart.
        Messaging.messaging().apnsToken = deviceToken
        let hex = ApnsTokenGate.hex(deviceToken)
        // The FCM token requests made before it can run now.
        apnsGate.receive(deviceToken)
        DispatchQueue.main.async { [weak self] in
            self?.channel?.invokeMethod(FcmDefinitions.CHANNEL_METHOD_NEW_NATIVE_TOKEN, arguments: hex)
        }
    }

    public func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) -> Bool {
        var info: [String: Any] = [:]
        for (key, value) in userInfo { info["\(key)"] = value }

        // Idempotency: a push already received creates nothing and emits no
        // event again.
        if FcmIdempotency.isDuplicate(FcmIdempotency.key(of: info), scope: FcmIdempotency.appScope) {
            completionHandler(.noData)
            return true
        }

        let lifeCycle = currentLifeCycle()
        if parser.isDisplayable(info) {
            let notificationId = generateId(info)
            var model = parser.buildAwesomeMap(
                notificationId: notificationId,
                userInfo: info,
                lifeCycle: lifeCycle
            )
            model[NotificationBuilder.pushUserInfoKey] = info
            AwesomeNotifications.shared.createNotification(model) { _ in
                completionHandler(.newData)
            }
        } else {
            let silentData = SilentDataModel()
            silentData.createdLifeCycle = lifeCycle
            silentData.fromData(info)
            // Deliver to the live app engine if possible, else a headless isolate.
            if silentHandle != 0, let channel = channel {
                var payload = silentData.toMap()
                payload[FcmDefinitions.SILENT_HANDLE] = NSNumber(value: silentHandle)
                DispatchQueue.main.async {
                    channel.invokeMethod(FcmDefinitions.CHANNEL_METHOD_SILENT_CALLBACK, arguments: payload)
                }
            } else {
                DartFcmBackgroundExecutor.shared.enqueue(silentData)
            }
            completionHandler(.newData)
        }
        return true
    }

    // MARK: - Helpers

    private func deliverCurrentToken() {
        guard FirebaseApp.app() != nil else { return }
        apnsGate.whenReady(firebaseHasToken: Messaging.messaging().apnsToken != nil) { [weak self] error in
            guard error == nil else { return }
            Messaging.messaging().token { [weak self] token, _ in
                guard let token = token else { return }
                FcmDefaultsManager.lastToken = token
                DispatchQueue.main.async {
                    self?.channel?.invokeMethod(FcmDefinitions.CHANNEL_METHOD_NEW_FCM_TOKEN, arguments: token)
                }
            }
        }
    }

    /// The APNs token may have arrived before Dart listened (or reached
    /// Firebase through another plugin): Dart gets it on initialize too.
    private func deliverCurrentNativeToken() {
        let known = apnsGate.nativeToken
            ?? (FirebaseApp.app() != nil ? Messaging.messaging().apnsToken : nil)
        guard let token = known else { return }
        channel?.invokeMethod(
            FcmDefinitions.CHANNEL_METHOD_NEW_NATIVE_TOKEN, arguments: ApnsTokenGate.hex(token))
    }

    /// 0.12.1: the core's lifecycle (an app woken in background by a push,
    /// never shown, is terminated).
    private func currentLifeCycle() -> NotificationLifeCycle {
        return AppLifeCycle.current
    }

    private func generateId(_ info: [String: Any]) -> Int {
        if let content = FcmJson.parseObject(info[FcmDefinitions.MODEL_CONTENT]),
           let id = content[Definitions.NOTIFICATION_ID] as? Int {
            return id
        }
        return Int(Date().timeIntervalSince1970 * 1000) & 0x7fffffff
    }
}
