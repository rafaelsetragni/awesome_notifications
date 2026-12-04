#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint awesome_notifications_live_activities.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'awesome_notifications_live_activities'
  s.version          = '1.0.0-dev.1'
  s.summary          = 'A new Flutter plugin project.'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }

  s.source           = { :path => '.' }
  s.source_files = ['awesome_notifications_live_activities/Sources/**/*.swift', 'awesome_notifications_live_activities/AwesomeNotificationsLiveActivitiesWidget/Sources/**/*.swift']

  # The privacy manifest (required reason APIs).
  s.resource_bundles = {'awesome_notifications_live_activities_privacy' => ['awesome_notifications_live_activities/Sources/awesome_notifications_live_activities/PrivacyInfo.xcprivacy']}

  s.dependency 'FlutterMacOS'
  # Ships inside awesome_notifications (see its IosAwnCore.podspec): the app's
  # Podfile points to it, since CocoaPods trunk no longer takes new pods.
  s.dependency 'IosAwnCore', '>= 1.0.0-dev.1'
  s.platform = :osx, '12.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
