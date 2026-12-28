cmake_minimum_required(VERSION 3.5.0)
project(linkdown CXX)
set(CMAKE_CXX_STANDARD 17)
include_directories(${CMAKE_CURRENT_SOURCE_DIR}/include)
add_library(linkdown SHARED linkdown_napi.cpp remux_napi.cpp)
target_link_libraries(linkdown PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a/libpython3.12.so.1.0
    libace_napi.z.so
    libhilog_ndk.z.so
    libnative_media_avsource.so
    libnative_media_avdemuxer.so
    libnative_media_avmuxer.so
    libnative_media_core.so
    libnative_media_codecbase.so
)
set_target_properties(linkdown PROPERTIES BUILD_RPATH "$ORIGIN")

add_library(panbridge SHARED pan_napi.cpp)
target_link_libraries(panbridge PUBLIC
    libace_napi.z.so
    libhilog_ndk.z.so
)
set_target_properties(panbridge PROPERTIES BUILD_RPATH "$ORIGIN")

add_library(ffmpegwrap SHARED ffmpegwrap_napi.cpp)
target_link_libraries(ffmpegwrap PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/libs/arm64-v8a/libffmpegcore.so
    libace_napi.z.so
)
set_target_properties(ffmpegwrap PROPERTIES BUILD_RPATH "$ORIGIN")
