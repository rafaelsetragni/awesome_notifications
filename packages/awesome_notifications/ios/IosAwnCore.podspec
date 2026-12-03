#
# The Flutter-free Apple engine of Awesome Notifications, shared by every
# awesome_notifications_* plugin and by the app's Notification Service Extension.
#
# CocoaPods trunk no longer accepts new pods, so this pod ships inside the
# awesome_notifications package and the app's Podfile points to it, on iOS:
#
#   pod 'IosAwnCore', :path => '.symlinks/plugins/awesome_notifications/ios'
#
# and on macOS (the same pod: CocoaPods doesn't follow the macOS folder's
# symlink to these sources):
#
#   pod 'IosAwnCore', :path => 'Flutter/ephemeral/.symlinks/plugins/awesome_notifications/ios'
#
Pod::Spec.new do |s|
  s.name             = 'IosAwnCore'
  # Always the version of the Dart package that ships it.
  s.version          = File.read(File.join(__dir__, '..', 'pubspec.yaml'))[/^version:\s*(\S+)/, 1]
  s.summary          = 'Flutter-free notification engine of Awesome Notifications.'
  s.description      = <<-DESC
The Apple-side native engine of Awesome Notifications. It has no Flutter
dependency, so both the Flutter plugins and a Notification Service Extension
can link it.
                       DESC
  s.homepage         = 'https://github.com/rafaelsetragni/awesome_notifications'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Rafael Setragni' => 'rafaelsetra@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'awesome_notifications/Sources/IosAwnCore/**/*.swift'
  # The privacy manifest (required reason APIs).
  s.resource_bundles = {'IosAwnCore_privacy' => ['awesome_notifications/Sources/IosAwnCore/PrivacyInfo.xcprivacy']}
  s.ios.deployment_target = '13.0'
  s.osx.deployment_target = '10.15'
  s.swift_version    = '5.9'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
