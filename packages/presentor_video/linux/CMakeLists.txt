cmake_minimum_required(VERSION 3.16)
project(presentor_video LANGUAGES CXX)

target_sources(${BINARY_NAME} PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/optional_video.cc")
target_link_options(${BINARY_NAME} PRIVATE
  "-Wl,--as-needed"
  "-Wl,--wrap=video_player_linux_plugin_register_with_registrar"
)
target_link_libraries(${BINARY_NAME} PRIVATE ${CMAKE_DL_LIBS})
