cmake_minimum_required(VERSION 3.20)
project(re4_coop_4p LANGUAGES C CXX RC)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
add_library(re4_coop_4p SHARED
  src/plugin.cpp src/common.cpp src/channel.cpp src/net.cpp src/steam.cpp src/status.cpp src/version.rc
  third_party/miniz/miniz.c)
target_compile_definitions(re4_coop_4p PRIVATE MINIZ_NO_STDIO MINIZ_NO_TIME MINIZ_NO_ARCHIVE_APIS MINIZ_NO_ZLIB_APIS)
target_link_libraries(re4_coop_4p PRIVATE ws2_32 iphlpapi winmm bcrypt user32 normaliz)
set_target_properties(re4_coop_4p PROPERTIES PREFIX "" MSVC_DEBUG_INFORMATION_FORMAT "")
if(MSVC)
  target_compile_options(re4_coop_4p PRIVATE /W4 /utf-8 /guard:cf)
  target_link_options(re4_coop_4p PRIVATE /guard:cf /Brepro /DEBUG:NONE)
else()
  # no build paths or build time in the file: the same source and compiler give the same .dll, byte for byte
  target_compile_options(re4_coop_4p PRIVATE -Wall -Wextra -Wno-unused-parameter "-ffile-prefix-map=${CMAKE_CURRENT_SOURCE_DIR}=.")
  target_link_options(re4_coop_4p PRIVATE -static -s -Wl,--no-insert-timestamp)
endif()
