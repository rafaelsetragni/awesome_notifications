import Foundation
import UserNotifications

/// The parts of `UNNotificationSettings` the permission statuses are resolved
/// from. A plain value, so the 0.12.1 rules can be tested without the
/// notification center (`UNNotificationSettings` has no public initializer).
public struct PermissionSettings {
    public var authorizationStatus: UNAuthorizationStatus
    public var alertSetting: UNNotificationSetting
    public var soundSetting: UNNotificationSetting
    public var badgeSetting: UNNotificationSetting
    /// Always `.notSupported` on macOS, which has no CarPlay.
    public var carPlaySetting: UNNotificationSetting
    public var criticalAlertSetting: UNNotificationSetting

    public init(
        authorizationStatus: UNAuthorizationStatus,
        alertSetting: UNNotificationSetting = .notSupported,
        soundSetting: UNNotificationSetting = .notSupported,
        badgeSetting: UNNotificationSetting = .notSupported,
        carPlaySetting: UNNotificationSetting = .notSupported,
        criticalAlertSetting: UNNotificationSetting = .notSupported
    ) {
        self.authorizationStatus = authorizationStatus
        self.alertSetting = alertSetting
        self.soundSetting = soundSetting
        self.badgeSetting = badgeSetting
        self.carPlaySetting = carPlaySetting
        self.criticalAlertSetting = criticalAlertSetting
    }

    public init(_ settings: UNNotificationSettings) {
        #if os(macOS)
        let carPlay: UNNotificationSetting = .notSupported
        #else
        let carPlay = settings.carPlaySetting
        #endif
        self.init(
            authorizationStatus: settings.authorizationStatus,
            alertSetting: settings.alertSetting,
            soundSetting: settings.soundSetting,
            badgeSetting: settings.badgeSetting,
            carPlaySetting: carPlay,
            criticalAlertSetting: settings.criticalAlertSetting)
    }
}

/// Permission statuses, ported from the 0.12.1 `PermissionManager`
/// (`getPermissionStatuses`, IosAwnCore a3e4808).
public final class PermissionManager {

    public static let shared = PermissionManager()
    private init() {}

    /// Whether this process is an app extension (a Notification Service
    /// Extension), where 0.12 reports every permission as granted.
    static var isRunningOnExtension: Bool = Bundle.main.bundlePath.hasSuffix(".appex")

    private static let criticalAlertsAskedKey = "awn.criticalAlertsAsked"

    /// Whether the critical-alert dialog was already requested: iOS shows it
    /// once, and the settings alone don't tell a refusal apart for sure.
    var criticalAlertsAsked: Bool {
        get { AwesomeAppGroup.shared.value(forKey: Self.criticalAlertsAskedKey) != nil }
        set {
            if newValue {
                AwesomeAppGroup.shared.set([true], forKey: Self.criticalAlertsAskedKey)
            } else {
                AwesomeAppGroup.shared.remove(forKey: Self.criticalAlertsAskedKey)
            }
        }
    }

    /// Answers each of [permissions] (the Dart `NotificationPermission` names)
    /// with its status name: `granted`, `denied`, `notDetermined` or
    /// `notSupported`. [channelKey] only matters for the channel-level
    /// permissions (Vibration, Light, …).
    public func getPermissionStatuses(
        _ permissions: [String],
        filteringByChannelKey channelKey: String?,
        whenGotResults completion: @escaping ([String: String]) -> Void
    ) {
        if Self.isRunningOnExtension {
            var statuses: [String: String] = [:]
            for permission in permissions {
                statuses[permission] = NotificationPermissionStatus.granted.rawValue
            }
            completion(statuses)
            return
        }

        UNUserNotificationCenter.current().getNotificationSettings { settings in
            CriticalAlertUtils.updateCache(from: settings)
            completion(self.resolveStatuses(
                permissions, settings: PermissionSettings(settings), channelKey: channelKey))
        }
    }

    // MARK: - 0.12.1 arePermissionsAllowed / shouldShowRationale

    /// The [permissions] allowed now, for the app and for [channelKey].
    public func arePermissionsAllowed(
        _ permissions: [String],
        filteringByChannelKey channelKey: String?,
        whenGotResults completion: @escaping ([String]) -> Void
    ) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            CriticalAlertUtils.updateCache(from: settings)
            completion(self.allowed(
                permissions, settings: PermissionSettings(settings), channelKey: channelKey))
        }
    }

    /// The [permissions] the user must be asked for again.
    public func shouldShowRationale(
        _ permissions: [String],
        whenGotResults completion: @escaping ([String]) -> Void
    ) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            CriticalAlertUtils.updateCache(from: settings)
            completion(self.needingRationale(permissions, settings: PermissionSettings(settings)))
        }
    }

    /// 0.12.1 `areNotificationsGloballyAllowed` (an extension always is).
    private func areGloballyAllowed(_ settings: PermissionSettings) -> Bool {
        if Self.isRunningOnExtension { return true }
        return Self.isAuthorized(settings.authorizationStatus)
    }

    /// 0.12.1: authorized, provisional and ephemeral (App Clips) allow; an
    /// unknown status doesn't.
    static func isAuthorized(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional: return true
        #if os(iOS)
        case .ephemeral: return true
        #endif
        default: return false
        }
    }

    func allowed(
        _ permissions: [String], settings: PermissionSettings, channelKey: String?
    ) -> [String] {
        guard areGloballyAllowed(settings) else { return [] }
        return permissions.compactMap { name in
            guard let permission = NotificationPermission(rawValue: name) else { return nil }
            // Quirk of 0.12.1: OverrideDnD is answered as CriticalAlert.
            let effective: NotificationPermission =
                permission == .overrideDnD ? .criticalAlert : permission
            let enabled: Bool
            switch effective {
            case .alert: enabled = settings.alertSetting == .enabled
            case .sound: enabled = settings.soundSetting == .enabled
            case .badge: enabled = settings.badgeSetting == .enabled
            case .car: enabled = settings.carPlaySetting == .enabled
            case .criticalAlert: enabled = settings.criticalAlertSetting == .enabled
            case .provisional: enabled = settings.authorizationStatus == .provisional
            default: enabled = true // Android only: allowed on Apple
            }
            guard enabled else { return nil }
            if let channelKey = channelKey,
               !isSpecifiedChannelPermissionAllowed(channelKey: channelKey, permission: permission) {
                return nil
            }
            return effective.rawValue
        }
    }

    func needingRationale(_ permissions: [String], settings: PermissionSettings) -> [String] {
        guard areGloballyAllowed(settings) else { return permissions }
        return permissions.compactMap { name in
            guard let permission = NotificationPermission(rawValue: name) else { return nil }
            switch permission {
            case .alert: return settings.alertSetting != .enabled ? name : nil
            case .sound: return settings.soundSetting != .enabled ? name : nil
            case .badge: return settings.badgeSetting != .enabled ? name : nil
            case .car: return settings.carPlaySetting != .enabled ? name : nil
            case .criticalAlert, .overrideDnD:
                return settings.criticalAlertSetting != .enabled
                    && settings.criticalAlertSetting != .notSupported
                    ? NotificationPermission.criticalAlert.rawValue : nil
            case .provisional: return settings.authorizationStatus != .provisional ? name : nil
            default: return nil // Android only: no intervention on Apple
            }
        }
    }

    // MARK: - 0.12.1 requestUserPermissions

    /// What a permission request does next, decided from the settings.
    enum RequestStep: Equatable {
        /// Answers these permissions as missing, without asking.
        case answer([String])
        /// Shows the system dialog for [request]; once granted, refreshes
        /// (updating [channelKey]'s channel), otherwise answers all as missing.
        case dialog(request: [String], channelKey: String?)
        /// Opens the app's settings and refreshes once the user is back.
        case settings
        /// Answers what is still missing now (updating the channel).
        case refresh
    }

    /// Asks the user for the [permissions] still missing and answers the ones
    /// still missing afterwards (empty = all allowed). Once the system dialog
    /// is no longer available, the settings open only with [openSettings].
    public func requestUserPermissions(
        _ permissions: [String],
        filteringByChannelKey channelKey: String?,
        openSettingsWhenDenied openSettings: Bool,
        whenUserReturns completion: @escaping ([String]) -> Void
    ) {
        let answer: ([String]) -> Void = { missing in
            DispatchQueue.main.async { completion(missing) }
        }
        // An extension never asks: there is no user to answer (0.12.1).
        if Self.isRunningOnExtension { return answer(permissions) }

        UNUserNotificationCenter.current().getNotificationSettings { settings in
            CriticalAlertUtils.updateCache(from: settings)
            let current = PermissionSettings(settings)
            let allowedNow = self.allowed(permissions, settings: current, channelKey: channelKey)
            let needed = permissions.filter { !allowedNow.contains($0) }
            let refresh = {
                self.refreshReturnedPermissions(needed, channelKey: channelKey, completion: answer)
            }
            switch self.requestStep(
                permissions, settings: current, channelKey: channelKey,
                openSettingsWhenDenied: openSettings,
                criticalAlertsAsked: self.criticalAlertsAsked
            ) {
            case .answer(let missing):
                answer(missing)
            case .refresh:
                refresh()
            case .settings:
                DispatchQueue.main.async { self.showSettingsPage(refresh) }
            case .dialog(let request, let dialogChannelKey):
                UNUserNotificationCenter.current().requestAuthorization(
                    options: self.authorizationOptions(request)
                ) { granted, error in
                    CriticalAlertUtils.clearCache()
                    if error == nil
                        && request.contains(NotificationPermission.criticalAlert.rawValue) {
                        self.criticalAlertsAsked = true
                    }
                    if let error = error {
                        NSLog("[AwesomeNotifications] requestAuthorization failed: %@", "\(error)")
                    }
                    if granted {
                        self.refreshReturnedPermissions(
                            needed, channelKey: dialogChannelKey, completion: answer)
                    } else {
                        answer(needed)
                    }
                }
            }
        }
    }

    /// The 0.12.1 decision, pure: [permissions] as asked, under [settings].
    func requestStep(
        _ permissions: [String],
        settings: PermissionSettings,
        channelKey: String?,
        openSettingsWhenDenied: Bool,
        criticalAlertsAsked: Bool = false
    ) -> RequestStep {
        let allowedNow = allowed(permissions, settings: settings, channelKey: channelKey)
        let needed = permissions.filter { !allowedNow.contains($0) }
        if needed.isEmpty { return .answer([]) }

        let critical = [NotificationPermission.criticalAlert.rawValue,
                        NotificationPermission.overrideDnD.rawValue]
        var requested = needed
        if requested.contains(where: critical.contains) && isCriticalAlertEntitlementMissing(settings) {
            NSLog("[AwesomeNotifications] Critical Alerts are not available for this project. "
                + "They require Apple's special entitlement.")
            if requested.count == 1 { return .answer(needed) }
            requested.removeAll(where: critical.contains)
        }
        if requested.isEmpty { return .answer(permissions) }

        // Refused already: iOS won't show the dialog again, so only the
        // settings can grant it.
        if criticalAlertsAsked
            && requested.contains(where: critical.contains)
            && isBaseNotificationAuthorizationGranted(settings)
            && settings.criticalAlertSetting == .disabled {
            return openSettingsWhenDenied ? .settings : .refresh
        }

        // 0.12.1 requestCriticalAlertPermissionIfNeeded: with the base
        // notifications granted, critical alerts get their own dialog.
        if requested.contains(where: critical.contains)
            && isBaseNotificationAuthorizationGranted(settings)
            && settings.criticalAlertSetting != .enabled
            && shouldRequestCriticalAlertAuthorization(settings) {
            return .dialog(request: criticalAlertDialogPermissions, channelKey: nil)
        }

        let rationale = needingRationale(requested, settings: settings)
        if rationale.isEmpty { return .refresh }
        if rationale.count == 1, critical.contains(rationale[0]),
           shouldRequestCriticalAlertAuthorization(settings) {
            return .dialog(request: criticalAlertDialogPermissions, channelKey: nil)
        }
        if !isBaseNotificationAuthorizationGranted(settings)
            && settings.authorizationStatus == .notDetermined {
            return .dialog(request: rationale, channelKey: channelKey)
        }
        // The dialog is no longer available: only the settings can grant it.
        return openSettingsWhenDenied ? .settings : .refresh
    }

    private var criticalAlertDialogPermissions: [String] {
        return [NotificationPermission.alert, .sound, .badge, .criticalAlert].map(\.rawValue)
    }

    /// 0.12.1: without the entitlement, the setting reads `.notSupported`
    /// before the base notifications are granted.
    private func isCriticalAlertEntitlementMissing(_ settings: PermissionSettings) -> Bool {
        return settings.criticalAlertSetting == .notSupported
            && !isBaseNotificationAuthorizationGranted(settings)
    }

    private func shouldRequestCriticalAlertAuthorization(_ settings: PermissionSettings) -> Bool {
        if settings.criticalAlertSetting == .disabled { return true }
        return settings.criticalAlertSetting == .notSupported
            && isBaseNotificationAuthorizationGranted(settings)
    }

    /// 0.12.1 `getIosPermissionsCode`.
    func authorizationOptions(_ permissions: [String]) -> UNAuthorizationOptions {
        var options: UNAuthorizationOptions = []
        for name in permissions {
            switch NotificationPermission(rawValue: name) {
            case .alert?: options.insert(.alert)
            case .sound?: options.insert(.sound)
            case .badge?: options.insert(.badge)
            #if os(iOS)
            case .car?: options.insert(.carPlay)
            #endif
            case .criticalAlert?: options.insert(.criticalAlert)
            case .provisional?: options.insert(.provisional)
            default: break
            }
        }
        return options
    }

    /// 0.12.1: what is allowed now (app-wide) turns the channel's switches on;
    /// answers what is still missing.
    private func refreshReturnedPermissions(
        _ permissions: [String],
        channelKey: String?,
        completion: @escaping ([String]) -> Void
    ) {
        arePermissionsAllowed(permissions, filteringByChannelKey: nil) { allowed in
            if let channelKey = channelKey {
                self.updateChannel(channelKey, throughPermissions: allowed)
            }
            completion(permissions.filter { !allowed.contains($0) })
        }
    }

    /// 0.12.1 `updateChannelModelThroughPermissions`.
    func updateChannel(_ channelKey: String, throughPermissions permissions: [String]) {
        guard !permissions.isEmpty,
              var channel = ChannelManager.shared.channel(forKey: channelKey) else { return }
        for name in permissions {
            switch NotificationPermission(rawValue: name) {
            case .alert?: channel[Definitions.NOTIFICATION_IMPORTANCE] = NotificationImportance.max.rawValue
            case .sound?: channel[Definitions.NOTIFICATION_PLAY_SOUND] = true
            case .badge?: channel[Definitions.NOTIFICATION_CHANNEL_SHOW_BADGE] = true
            case .vibration?: channel[Definitions.NOTIFICATION_ENABLE_VIBRATION] = true
            case .light?: channel[Definitions.NOTIFICATION_ENABLE_LIGHTS] = true
            case .criticalAlert?: channel[Definitions.NOTIFICATION_CHANNEL_CRITICAL_ALERTS] = true
            default: break
            }
        }
        ChannelManager.shared.setChannel(channel)
    }

    // MARK: - Settings page (0.12.1 showNotificationConfigPage)

    /// Opens the app's settings (the bridge owns UIKit / AppKit); false when it can't.
    public var openSettings: (() -> Bool)?
    private var waiting: [() -> Void] = []

    /// Answers once the user is back in the app, or now when nothing opened.
    public func showSettingsPage(_ completion: @escaping () -> Void) {
        if openSettings?() == true { waiting.append(completion) } else { completion() }
    }

    /// The app is active again: answers the pages the user came back from.
    public func onForeground() {
        let answered = waiting
        waiting.removeAll()
        answered.forEach { $0() }
    }

    /// The status of each permission under [settings] (pure; 0.12.1 rules).
    public func resolveStatuses(
        _ permissions: [String],
        settings: PermissionSettings,
        channelKey: String?
    ) -> [String: String] {
        var statuses: [String: String] = [:]
        for permission in permissions {
            statuses[permission] = resolvePermissionStatus(
                permission, settings: settings, channelKey: channelKey).rawValue
        }
        return statuses
    }

    func resolvePermissionStatus(
        _ permission: String,
        settings: PermissionSettings,
        channelKey: String?
    ) -> NotificationPermissionStatus {
        guard let permissionEnum = NotificationPermission(rawValue: permission) else {
            return .notSupported
        }

        switch permissionEnum {
        case .criticalAlert, .overrideDnD:
            return resolveCriticalAlertStatus(settings)

        case .alert:
            return resolveSettingStatus(settings, settings.alertSetting)

        case .sound:
            return resolveSettingStatus(settings, settings.soundSetting)

        case .badge:
            return resolveSettingStatus(settings, settings.badgeSetting)

        case .car:
            return resolveSettingStatus(settings, settings.carPlaySetting)

        case .provisional:
            switch settings.authorizationStatus {
            case .provisional: return .granted
            case .notDetermined: return .notDetermined
            case .denied: return .denied
            default: return .notDetermined
            }

        default:
            // Vibration, Light, PreciseAlarms, FullScreenIntent: allowed without
            // a channel, otherwise as the channel configures them.
            if channelKey == nil
                || isSpecifiedChannelPermissionAllowed(channelKey: channelKey!, permission: permissionEnum) {
                return .granted
            }
            return .denied
        }
    }

    private func resolveSettingStatus(
        _ settings: PermissionSettings,
        _ setting: UNNotificationSetting
    ) -> NotificationPermissionStatus {
        if settings.authorizationStatus == .notDetermined { return .notDetermined }
        if settings.authorizationStatus == .denied { return .denied }
        switch setting {
        case .enabled: return .granted
        case .notSupported: return .notSupported
        default: return .denied
        }
    }

    /// Critical alerts: granted once enabled. Without the entitlement the
    /// setting is `.notSupported`: then, once the base notifications are
    /// granted, it reads `notDetermined` (never requested yet) — 0.12.1 quirk —
    /// and `notSupported` otherwise.
    private func resolveCriticalAlertStatus(_ settings: PermissionSettings) -> NotificationPermissionStatus {
        switch settings.criticalAlertSetting {
        case .enabled:
            return .granted
        case .notSupported:
            return isBaseNotificationAuthorizationGranted(settings) ? .notDetermined : .notSupported
        default:
            break
        }
        if settings.authorizationStatus == .notDetermined { return .notDetermined }
        if settings.authorizationStatus == .denied { return .denied }
        return .notDetermined
    }

    private func isBaseNotificationAuthorizationGranted(_ settings: PermissionSettings) -> Bool {
        return settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
    }

    /// 0.12 `isSpecifiedChannelPermissionAllowed`: an unknown channel or a
    /// channel of importance None allows nothing; otherwise each permission
    /// follows its channel switch (defaults as 0.12: vibration and lights on,
    /// sound on, badge off).
    func isSpecifiedChannelPermissionAllowed(
        channelKey: String,
        permission: NotificationPermission
    ) -> Bool {
        guard let channel = ChannelManager.shared.channel(forKey: channelKey) else { return false }
        let importance = NotificationImportance.from(channel[Definitions.NOTIFICATION_IMPORTANCE])
        if importance == .none { return false }
        let mapUtils = MapUtils.shared
        switch permission {
        case .alert:
            return importance == .max || importance == .high
        case .sound:
            return mapUtils.getBool(channel[Definitions.NOTIFICATION_PLAY_SOUND]) ?? true
        case .vibration:
            return mapUtils.getBool(channel[Definitions.NOTIFICATION_ENABLE_VIBRATION]) ?? true
        case .light:
            return mapUtils.getBool(channel[Definitions.NOTIFICATION_ENABLE_LIGHTS]) ?? true
        case .badge:
            return mapUtils.getBool(channel[Definitions.NOTIFICATION_CHANNEL_SHOW_BADGE]) ?? false
        case .criticalAlert:
            return CriticalAlertUtils.isCriticalAlertRequested(channel: channel)
        default:
            return true
        }
    }
}
