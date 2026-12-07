#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint awesome_notifications.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'awesome_notifications'
  s.version          = '1.0.0-dev.1'
  s.summary          = 'Local and push notifications plugin (iOS bridge).'
  s.description      = <<-DESC
Flutter bridge for Awesome Notifications on iOS. Translates method-channel calls
into the Flutter-free IosAwnCore engine.
                       DESC
  s.homepage         = 'https://github.com/rafaelsetragni/awesome_notifications'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Rafael Setragni' => 'rafaelsetra@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files = 'awesome_notifications/Sources/awesome_notifications/**/*.swift'
  s.dependency 'Flutter'
  # Ships inside awesome_notifications (see its IosAwnCore.podspec): the app's
  # Podfile points to it, since CocoaPods trunk no longer takes new pods.
  s.dependency 'IosAwnCore', '>= 1.0.0-dev.1'
  s.platform = :ios, '13.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # The privacy manifest (required reason APIs).
  s.resource_bundles = {'awesome_notifications_privacy' => ['awesome_notifications/Sources/awesome_notifications/PrivacyInfo.xcprivacy']}
end
