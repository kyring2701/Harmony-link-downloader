cmake_minimum_required(VERSION 3.5.0)
project(panl6napi CXX)
set(CMAKE_CXX_STANDARD 17)

add_library(panl6napi SHARED napi_init.cpp)
target_link_libraries(panl6napi PUBLIC
    libace_napi.z.so
    libhilog_ndk.z.so
)
set_target_properties(panl6napi PROPERTIES BUILD_RPATH "$ORIGIN")
