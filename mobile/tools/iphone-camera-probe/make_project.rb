require "fileutils"
require "xcodeproj"

here = __dir__
proj_path = File.join(here, 'CameraProbe.xcodeproj')
FileUtils.rm_rf(proj_path)
project = Xcodeproj::Project.new(proj_path)
target = project.new_target(:application, 'CameraProbe', :ios, '18.0')
group = project.main_group.new_group('Sources', here)
files = %w[CameraProbe.swift WifiProbe.swift PtpIpClient.swift].map { |name| group.new_file(File.join(here, name)) }
target.add_file_references(files)
res = project.main_group.new_group('Resources', here)
res.new_file(File.join(here, 'Info.plist'))
%w[ImageCaptureCore SwiftUI UIKit].each do |fw|
  ref = project.frameworks_group.new_file("System/Library/Frameworks/#{fw}.framework")
  target.frameworks_build_phase.add_file_reference(ref)
end
target.build_configurations.each do |config|
  s = config.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'dev.photocraft.cameraprobe'
  s['INFOPLIST_FILE'] = File.join(here, 'Info.plist')
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['DEVELOPMENT_TEAM'] = '5YS968TR5K'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '18.0'
  s['ONLY_ACTIVE_ARCH'] = 'YES'
  s['SWIFT_OPTIMIZATION_LEVEL'] = '-O'
end
project.recreate_user_schemes
project.save
puts 'saved'
