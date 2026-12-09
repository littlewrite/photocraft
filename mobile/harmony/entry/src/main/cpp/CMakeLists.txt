cmake_minimum_required(VERSION 3.16)
project(PhotoCraftHarmony LANGUAGES CXX)

add_library(entry SHARED editor_surface.cpp)
target_include_directories(entry PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../ffi/include")
target_compile_features(entry PRIVATE cxx_std_17)
target_link_directories(entry PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a")
target_link_libraries(entry PRIVATE
  libace_napi.z.so
  ace_ndk.z
  native_window
  hilog_ndk.z
  -lphotocraft_mobile_ffi
)
