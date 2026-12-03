#
# The Flutter-free part of awesome_notifications_fcm, for the app's Notification Service
# Extension. CocoaPods trunk no longer accepts new pods, so this pod ships inside
# the awesome_notifications_fcm package and the extension's target in the Podfile points to it:
#
#   pod 'AwesomeNotificationsFcmExtension', :path => '.symlinks/plugins/awesome_notifications_fcm/ios'
#
Pod::Spec.new do |s|
  s.name             = 'AwesomeNotificationsFcmExtension'
  # Always the version of the Dart package that ships it.
  s.version          = File.read(File.join(__dir__, '..', 'pubspec.yaml'))[/^version:\s*(\S+)/, 1]
  s.summary          = 'Shows Firebase Cloud Messaging pushes from the Notification Service Extension.'
  s.homepage         = 'https://github.com/rafaelsetragni/awesome_notifications'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Rafael Setragni' => 'rafaelsetra@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'awesome_notifications_fcm/Sources/AwesomeNotificationsFcmExtension/**/*.swift'
  s.dependency 'IosAwnCore', '>= 1.0.0-dev.1'
  s.ios.deployment_target = '15.0'
  s.swift_version    = '5.9'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
