cmake_minimum_required(VERSION 3.16)
project(PhotoCraftHarmony LANGUAGES CXX)

# The shared SwiftUI tree, compiled for HarmonyOS by ../../../../build-swift.sh.
# SwiftPM cannot link it here (the static musl SDK ships a non-PIC libc++), so
# the objects are linked into this module directly — the path the runtime probe
# proved before the product took it.
set(SWIFT_INPUTS "$ENV{PHOTOCRAFT_SWIFT_INPUTS}")
if(NOT SWIFT_INPUTS)
  get_filename_component(SWIFT_INPUTS "${CMAKE_CURRENT_SOURCE_DIR}/../../../../.swift/runtime" ABSOLUTE)
endif()
if(NOT EXISTS "${SWIFT_INPUTS}/PhotoCraftMobile.o")
  message(FATAL_ERROR
    "Missing ${SWIFT_INPUTS}/PhotoCraftMobile.o — run mobile/harmony/build-swift.sh first")
endif()

set(NATIVEAPI_SWIFT_PATH "$ENV{NATIVEAPI_SWIFT_PATH}")
if(NOT NATIVEAPI_SWIFT_PATH)
  get_filename_component(NATIVEAPI_SWIFT_PATH
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../../../nativeapi/bindings/swift" ABSOLUTE)
endif()
add_subdirectory("${NATIVEAPI_SWIFT_PATH}/ohos" nativeapi-swift-ohos)

add_library(entry SHARED
  editor_surface.cpp
  harmony_app_host.cpp
  "${SWIFT_INPUTS}/PhotoCraftMobile.o"
  "${SWIFT_INPUTS}/SwiftUIRuntime.o"
  "${SWIFT_INPUTS}/SwiftUIHarmony.o"
  "${SWIFT_INPUTS}/SwiftUI.o"
  "${SWIFT_INPUTS}/Combine.o"
)
target_include_directories(entry PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../ffi/include")
target_compile_features(entry PRIVATE cxx_std_17)
# Every symbol the shared tree needs must resolve here: a missing one would
# otherwise surface as a blank screen at runtime instead of a build failure.
target_link_options(entry PRIVATE -Wl,--no-undefined -Wl,--exclude-libs,ALL)
nativeapi_target_link_swift_ohos(entry "${SWIFT_INPUTS}")
if(EXISTS "${SWIFT_INPUTS}/libswiftObservation.a")
  target_link_libraries(entry PRIVATE "${SWIFT_INPUTS}/libswiftObservation.a")
endif()
target_link_directories(entry PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a")
target_link_libraries(entry PRIVATE
  libace_napi.z.so
  ace_ndk.z
  native_window
  native_drawing
  hilog_ndk.z
  c++_shared
  uv
  dl
  m
  -lphotocraft_mobile_ffi
)
