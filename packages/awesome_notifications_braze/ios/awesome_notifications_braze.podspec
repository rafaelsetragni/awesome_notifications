#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint awesome_notifications_braze.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'awesome_notifications_braze'
  # Always the version of the Dart package that ships it.
  s.version          = File.read(File.join(__dir__, '..', 'pubspec.yaml'))[/^version:\s*(\S+)/, 1]
  s.summary          = 'Braze pushes shown by awesome_notifications.'
  s.description      = <<-DESC
Gives Braze the device token, the background pushes and the responses to the
Braze pushes the awesome_notifications core shows.
                       DESC
  s.homepage         = 'https://discord.awesome-notifications.carda.me/'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Rafael Setragni' => 'rafaelsetragni@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files = 'awesome_notifications_braze/Sources/awesome_notifications_braze/**/*.swift'
  # The privacy manifest (required reason APIs).
  s.resource_bundles = {'awesome_notifications_braze_privacy' => ['awesome_notifications_braze/Sources/awesome_notifications_braze/PrivacyInfo.xcprivacy']}

  s.dependency 'Flutter'
  # Ships inside awesome_notifications (see its IosAwnCore.podspec): the app's
  # Podfile points to it, since CocoaPods trunk no longer takes new pods.
  s.dependency 'IosAwnCore', '>= 1.0.0-dev.1'
  # The Braze Swift SDK braze_plugin uses.
  s.dependency 'BrazeKit', '>= 19.2.0', '< 20.0'
  # BrazeKit ships as a static framework.
  s.static_framework = true

  s.platform = :ios, '15.0'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386'
  }
  s.swift_version = '5.0'
end
