#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
#
Pod::Spec.new do |s|
  s.name             = 'awesome_notifications_onesignal'
  # Always the version of the Dart package that ships it.
  s.version          = File.read(File.join(__dir__, '..', 'pubspec.yaml'))[/^version:\s*(\S+)/, 1]
  s.summary          = 'OneSignal pushes shown by awesome_notifications.'
  s.description      = <<-DESC
Makes every OneSignal push be built and shown by the awesome_notifications core,
with the official OneSignal plugin kept for everything else.
                       DESC
  s.homepage         = 'https://discord.awesome-notifications.carda.me/'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Rafael Setragni' => 'rafaelsetragni@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files = 'awesome_notifications_onesignal/Sources/awesome_notifications_onesignal/**/*.swift'
  # The privacy manifest (required reason APIs).
  s.resource_bundles = {'awesome_notifications_onesignal_privacy' => ['awesome_notifications_onesignal/Sources/awesome_notifications_onesignal/PrivacyInfo.xcprivacy']}

  s.dependency 'Flutter'
  # Ships inside awesome_notifications (see its IosAwnCore.podspec): the app's
  # Podfile points to it, since CocoaPods trunk no longer takes new pods.
  s.dependency 'IosAwnCore', '>= 1.0.0-dev.1'
  s.dependency 'awesome_notifications'

  s.platform = :ios, '15.0'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386'
  }
  s.swift_version = '5.0'
end
