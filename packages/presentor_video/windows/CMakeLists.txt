cmake_minimum_required(VERSION 3.14)
project(presentor_video LANGUAGES CXX)

set(PLUGIN_NAME "presentor_video_plugin")
add_library(${PLUGIN_NAME} SHARED "presentor_video_plugin.cpp")
apply_standard_settings(${PLUGIN_NAME})
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL NOMINMAX)
target_include_directories(${PLUGIN_NAME} PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter flutter_wrapper_plugin mfplat mfuuid oleaut32 windowscodecs
)
set(presentor_video_bundled_libraries "" PARENT_SCOPE)
