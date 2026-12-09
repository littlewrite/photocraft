require "fileutils"
require "xcodeproj"

here = __dir__
proj_path = File.join(here, "PhotoCraftUITest.xcodeproj")
FileUtils.rm_rf(proj_path)
project = Xcodeproj::Project.new(proj_path)

host = project.new_target(:application, "UITestHost", :ios, "18.5")
host_group = project.main_group.new_group("Sources", here)
host.add_file_references([host_group.new_file(File.join(here, "Sources/HostApp.swift"))])
host.build_configurations.each do |config|
  s = config.build_settings
  s["PRODUCT_BUNDLE_IDENTIFIER"] = "dev.photocraft.uitesthost"
  s["INFOPLIST_FILE"] = "Sources/Info.plist"
  s["GENERATE_INFOPLIST_FILE"] = "NO"
  s["CODE_SIGN_STYLE"] = "Automatic"
  s["SWIFT_VERSION"] = "5.0"
  s["TARGETED_DEVICE_FAMILY"] = "1,2"
  s["IPHONEOS_DEPLOYMENT_TARGET"] = "18.5"
  s["ONLY_ACTIVE_ARCH"] = "YES"
end

tests = project.new_target(:ui_test_bundle, "PhotoCraftUITests", :ios, "18.5")
test_group = project.main_group.new_group("Tests", here)
tests.add_file_references([test_group.new_file(File.join(here, "Tests/PhotoCraftUITests.swift"))])
tests.add_dependency(host)
tests.build_configurations.each do |config|
  s = config.build_settings
  s["PRODUCT_BUNDLE_IDENTIFIER"] = "dev.photocraft.uitesthost.uitests"
  s["GENERATE_INFOPLIST_FILE"] = "YES"
  s["TEST_TARGET_NAME"] = "UITestHost"
  s["TEST_HOST"] = ""
  s["CODE_SIGN_STYLE"] = "Automatic"
  s["SWIFT_VERSION"] = "5.0"
  s["TARGETED_DEVICE_FAMILY"] = "1,2"
  s["IPHONEOS_DEPLOYMENT_TARGET"] = "18.5"
  s["ONLY_ACTIVE_ARCH"] = "YES"
  s["LD_RUNPATH_SEARCH_PATHS"] = "$(inherited) @executable_path/Frameworks @loader_path/Frameworks"
end

scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(host)
scheme.add_test_target(tests)
scheme.set_launch_target(host)
scheme.save_as(proj_path, "PhotoCraftUITests", true)
project.save
puts "built #{proj_path}"
