import AppKit
import SwiftUI
import IosAwnCore

/// The call windows of macOS: a floating panel per call, over the other
/// windows and on every Space, while the app runs (the call posts no
/// notification). Ringing: the caller's name, the call's state, the avatar,
/// Decline and Accept. Afterwards: the time of the call and Hang up. The
/// windows show while the app is in the background; in the foreground the
/// app shows the call itself.
final class CallWindowPanel: NSObject, CallWindowPresenter {

    private var panels: [String: NSPanel] = [:]
    private var models: [String: CallWindowModel] = [:]
    private var ringers: [String: CallRinger] = [:]

    override init() {
        super.init()
        // The app goes to the foreground or the background.
        let center = NotificationCenter.default
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
                     NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification] {
            center.addObserver(self, selector: #selector(appChanged(_:)), name: name, object: nil)
        }
    }

    @objc private func appChanged(_ notification: Notification) {
        for (callId, panel) in panels {
            if let call = models[callId]?.call { setVisible(panel, shows(call)) }
        }
    }

    /// Whether the app is in the foreground: active, with one of its own
    /// windows on screen.
    private static var appInForeground: Bool {
        guard NSApp.isActive else { return false }
        return NSApp.windows.contains {
            !($0 is NSPanel) && $0.styleMask.contains(.titled) && $0.isVisible && !$0.isMiniaturized
        }
    }

    /// Whether the call's window shows: not while the app is in the
    /// foreground (the app shows the call itself).
    private func shows(_ call: NotificationCall) -> Bool {
        !CallWindowPanel.appInForeground
    }

    private func setVisible(_ panel: NSPanel, _ visible: Bool) {
        if !visible {
            panel.orderOut(nil)
        } else if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func show(_ call: NotificationCall, model callModel: [String: Any], title: String, subtitle: String) {
        if call.state == .incoming {
            if ringers[call.callId] == nil, let ringer = CallRinger(callModel) {
                ringers[call.callId] = ringer
                ringer.start()
            }
        } else {
            ringers.removeValue(forKey: call.callId)?.stop()
        }
        let visible = shows(call)
        if let model = models[call.callId] {
            model.update(call, title: title, subtitle: subtitle)
            if let panel = panels[call.callId] { setVisible(panel, visible) }
            return
        }
        let callId = call.callId
        let video = call.video
        let model = CallWindowModel(call, title: title, subtitle: subtitle, onOpen: {
            // A tap on the body opens the app, as on a notification.
            CallWindowPanel.bringAppToFront()
            CallManager.shared.windowOpened(callId)
        }, onAction: { action in
            // Accepting a video call brings the app to the front (the video
            // is there); the other buttons leave it where it is.
            if action == .accept && video { CallWindowPanel.bringAppToFront() }
            CallManager.shared.windowAction(callId, action)
        })
        loadAvatar(call.caller.avatar, into: model)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: CallWindowView.width, height: CallWindowView.height),
            // No close button: the call is only in this window (no
            // notification), so it leaves through its buttons or its end.
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.title = title
        panel.contentView = NSHostingView(rootView: CallWindowView(model: model))
        place(panel)
        panels[callId] = panel
        models[callId] = model
        if visible { panel.orderFrontRegardless() }
    }

    func close(_ callId: String) {
        ringers.removeValue(forKey: callId)?.stop()
        models.removeValue(forKey: callId)
        panels.removeValue(forKey: callId)?.close()
    }

    /// Brings the app to the front: its main window, restored when it was
    /// minimized, becomes the key window of the active app. The call window
    /// doesn't activate the app by itself (it's a non-activating panel), and
    /// since macOS 14 an activation is only granted with `activate()`.
    static func bringAppToFront() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        // The app's own windows (titled, not panels): the main one, else one
        // in the Dock, else a visible one.
        let windows = NSApp.windows.filter { !($0 is NSPanel) && $0.styleMask.contains(.titled) }
        let main = NSApp.mainWindow.flatMap { windows.contains($0) ? $0 : nil }
            ?? windows.first { $0.isMiniaturized }
            ?? windows.first { $0.isVisible }
            ?? windows.first
        guard let window = main else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    /// Top right of the screen, below the menu bar, where the notifications
    /// show; each new call a bit lower.
    private func place(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let margin: CGFloat = 16
        let offset = CGFloat(panels.count) * 32
        panel.setFrameTopLeftPoint(NSPoint(
            x: visible.maxX - panel.frame.width - margin,
            y: visible.maxY - margin - offset))
    }

    /// The avatar loads off the main thread (it may be downloaded).
    private func loadAvatar(_ source: String?, into model: CallWindowModel) {
        guard let source = source, !source.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let image = BitmapUtils.shared.getBitmapFromSource(source)
            DispatchQueue.main.async { [weak model] in model?.avatar = image }
        }
    }
}

/// The ring of a call while it rings, as its notification would sound: none
/// when the notification or its channel plays no sound; else the
/// notification's `customSound` or the channel's `soundSource` (an asset, a
/// file or a `.aiff` resource of the app) on a loop; else the iPhone's
/// ringtone macOS keeps for FaceTime, on a loop; else a system sound every
/// two seconds.
final class CallRinger {
    private let sound: NSSound
    private let repeats: Bool
    private var timer: Timer?

    /// Nil when the call plays no sound.
    init?(_ model: [String: Any]) {
        let maps = MapUtils.shared
        let content = (model[Definitions.NOTIFICATION_CONTENT] as? [String: Any]) ?? [:]
        let channel = ChannelManager.shared.channel(
            forKey: maps.getString(content[Definitions.NOTIFICATION_CHANNEL_KEY]))
        let plays = (maps.getBool(content[Definitions.NOTIFICATION_PLAY_SOUND]) ?? true)
            && (maps.getBool(channel?[Definitions.NOTIFICATION_PLAY_SOUND]) ?? true)
        guard plays else { return nil }
        let source = maps.getString(content[Definitions.NOTIFICATION_CUSTOM_SOUND])
            ?? maps.getString(channel?[Definitions.NOTIFICATION_SOUND_SOURCE])
        if let url = CallRinger.file(of: source), let own = NSSound(contentsOf: url, byReference: true) {
            sound = own
            repeats = false
        } else if let ringtone = CallRinger.systemRingtone() {
            sound = ringtone
            repeats = false
        } else if let system = NSSound(named: NSSound.Name("Submarine")) {
            sound = system
            repeats = true
        } else {
            return nil
        }
    }

    func start() {
        if repeats {
            sound.play()
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                self?.sound.play()
            }
        } else {
            sound.loops = true
            sound.play()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        sound.stop()
    }

    /// The iPhone's default ringtone, which macOS keeps for FaceTime
    /// (Reflection, else Opening). Nil where the system has none.
    static func systemRingtone() -> NSSound? {
        let folder = "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/"
        for name in ["Reflection", "Opening"] {
            let url = URL(fileURLWithPath: folder + name + ".m4r")
            if let sound = NSSound(contentsOf: url, byReference: true) { return sound }
        }
        return nil
    }

    /// The file of a sound reference: `asset://`, `file://` or a `.aiff`
    /// `resource://` of the app bundle (as the notification sounds).
    static func file(of source: String?) -> URL? {
        guard let source = source, !source.isEmpty else { return nil }
        let lower = source.lowercased()
        var path: String?
        if lower.hasPrefix("file://") {
            path = String(source.dropFirst(7))
        } else if lower.hasPrefix("asset://") {
            path = Bundle.main.bundlePath
                + "/Contents/Frameworks/App.framework/Resources/flutter_assets/"
                + source.dropFirst(8)
        } else if lower.hasPrefix("resource://") {
            let name = (String(source.dropFirst(11)) as NSString).lastPathComponent
            return Bundle.main.url(forResource: name, withExtension: "aiff")
        }
        guard let file = path, FileManager.default.fileExists(atPath: file) else { return nil }
        return URL(fileURLWithPath: file)
    }
}

/// What a call window shows.
final class CallWindowModel: ObservableObject {
    @Published private(set) var call: NotificationCall
    @Published private(set) var title: String
    @Published private(set) var subtitle: String
    @Published var avatar: NSImage?
    let onOpen: () -> Void
    let onAction: (CallAction) -> Void

    init(_ call: NotificationCall, title: String, subtitle: String,
         onOpen: @escaping () -> Void, onAction: @escaping (CallAction) -> Void) {
        self.call = call
        self.title = title
        self.subtitle = subtitle
        self.onOpen = onOpen
        self.onAction = onAction
    }

    func update(_ call: NotificationCall, title: String, subtitle: String) {
        self.call = call
        self.title = title
        self.subtitle = subtitle
    }

    var ringing: Bool { call.state == .incoming }

    /// The call's start, for its timer (an answered call).
    var startedAt: Date? {
        guard !ringing, call.state != .outgoing, let millis = call.startedAt else { return nil }
        return Date(timeIntervalSince1970: Double(millis) / 1000)
    }

    /// The initials shown when the call has no avatar.
    var initials: String {
        let words = call.name.split(separator: " ").prefix(2)
        return words.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}

struct CallWindowView: View {
    static let width: CGFloat = 300
    static let height: CGFloat = 400

    @ObservedObject var model: CallWindowModel

    var body: some View {
        VStack(spacing: 0) {
            Text(model.title)
                .font(.system(size: 24, weight: .bold))
                .lineLimit(1)
                .padding(.top, 40)
                .padding(.horizontal, 24)
            subtitle
                .font(.system(size: 16))
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)
                .padding(.top, 4)
                .padding(.horizontal, 24)
            avatar
                .frame(width: 120, height: 120)
                .clipShape(Circle())
                .padding(.top, 24)
            Spacer(minLength: 24)
            HStack(spacing: 56) { buttons }
                .padding(.bottom, 24)
        }
        .foregroundColor(.white)
        .frame(width: Self.width, height: Self.height)
        // A tap outside the buttons opens the app.
        .contentShape(Rectangle())
        .onTapGesture { model.onOpen() }
        .background(VisualEffect().ignoresSafeArea())
    }

    @ViewBuilder private var subtitle: some View {
        if let start = model.startedAt {
            TimelineView(.periodic(from: start, by: 1)) { context in
                Text("\(model.subtitle) · \(Self.elapsed(from: start, to: context.date))")
                    .monospacedDigit()
            }
        } else {
            Text(model.subtitle)
        }
    }

    @ViewBuilder private var avatar: some View {
        if let image = model.avatar {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                Color.gray.opacity(0.5)
                Text(model.initials).font(.system(size: 44, weight: .semibold))
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        let call = model.call
        if model.ringing {
            if call.has(.decline) {
                CallButton(label: call.text(CallKeys.textDecline), symbol: "phone.down.fill",
                           color: Color(red: 0.86, green: 0.16, blue: 0.24)) { model.onAction(.decline) }
            }
            if call.has(.accept) {
                CallButton(label: call.text(CallKeys.textAccept),
                           symbol: call.video ? "video.fill" : "phone.fill",
                           color: Color(red: 0.36, green: 0.84, blue: 0.40)) { model.onAction(.accept) }
            }
        } else if call.has(.hangUp) {
            CallButton(label: call.text(CallKeys.textHangUp), symbol: "phone.down.fill",
                       color: Color(red: 0.86, green: 0.16, blue: 0.24)) { model.onAction(.hangUp) }
        }
    }

    static func elapsed(from start: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        let (h, m, s) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

private struct CallButton: View {
    let label: String
    let symbol: String
    let color: Color
    let action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .semibold))
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(color))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            Text(label).font(.system(size: 16)).foregroundColor(.white.opacity(0.85))
        }
    }
}

/// The dark, translucent background of the system's HUD windows.
private struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
