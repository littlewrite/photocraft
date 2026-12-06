cmake_minimum_required(VERSION 3.16)
project(PhotoCraftHarmonySpike LANGUAGES CXX)

add_library(entry SHARED xcomponent_clear.cpp)
target_compile_features(entry PRIVATE cxx_std_17)
target_link_directories(entry PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a")
target_link_libraries(entry PRIVATE
  libace_napi.z.so
  ace_ndk.z
  native_window
  EGL
  GLESv3
  hilog_ndk.z
  -lphotocraft_mobile_ffi
)
