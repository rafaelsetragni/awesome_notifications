#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint awesome_notifications_fcm.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'awesome_notifications_fcm'
  s.version          = '1.0.0-dev.1'
  s.summary          = 'A new Flutter plugin project.'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }

  s.source           = { :path => '.' }
  s.source_files = 'awesome_notifications_fcm/Sources/awesome_notifications_fcm/**/*.swift'

  # The privacy manifest (required reason APIs).
  s.resource_bundles = {'awesome_notifications_fcm_privacy' => ['awesome_notifications_fcm/Sources/awesome_notifications_fcm/PrivacyInfo.xcprivacy']}

  s.dependency 'FlutterMacOS'
  # Ships inside awesome_notifications (see its IosAwnCore.podspec): the app's
  # Podfile points to it, since CocoaPods trunk no longer takes new pods.
  s.dependency 'IosAwnCore', '>= 1.0.0-dev.1'
  s.dependency 'FirebaseCore'
  s.dependency 'FirebaseMessaging'

  s.platform = :osx, '10.15'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
