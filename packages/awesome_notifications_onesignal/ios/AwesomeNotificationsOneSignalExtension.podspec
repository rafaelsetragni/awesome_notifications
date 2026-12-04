#
# The Flutter-free part of awesome_notifications_onesignal, for the app's Notification Service
# Extension. CocoaPods trunk no longer accepts new pods, so this pod ships inside
# the awesome_notifications_onesignal package and the extension's target in the Podfile points to it:
#
#   pod 'AwesomeNotificationsOneSignalExtension', :path => '.symlinks/plugins/awesome_notifications_onesignal/ios'
#
Pod::Spec.new do |s|
  s.name             = 'AwesomeNotificationsOneSignalExtension'
  # Always the version of the Dart package that ships it.
  s.version          = File.read(File.join(__dir__, '..', 'pubspec.yaml'))[/^version:\s*(\S+)/, 1]
  s.summary          = 'Shows OneSignal pushes from the Notification Service Extension.'
  s.homepage         = 'https://github.com/rafaelsetragni/awesome_notifications'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Rafael Setragni' => 'rafaelsetra@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'awesome_notifications_onesignal/Sources/AwesomeNotificationsOneSignalExtension/**/*.swift'
  s.resource_bundles = {'AwesomeNotificationsOneSignalExtension_privacy' => ['awesome_notifications_onesignal/Sources/AwesomeNotificationsOneSignalExtension/PrivacyInfo.xcprivacy']}
  s.dependency 'IosAwnCore', '>= 1.0.0-dev.1'
  # The OneSignal SDK's extension helpers (the version onesignal_flutter's pod uses).
  s.dependency 'OneSignalXCFramework/OneSignalExtension', '>= 5.8.1', '< 6.0'
  s.ios.deployment_target = '15.0'
  s.swift_version    = '5.9'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
