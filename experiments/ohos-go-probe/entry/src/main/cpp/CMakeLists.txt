cmake_minimum_required(VERSION 3.5.0)
project(probenapi CXX)
set(CMAKE_CXX_STANDARD 17)

add_library(probenapi SHARED napi_init.cpp)
target_link_libraries(probenapi PUBLIC
    libace_napi.z.so
    libhilog_ndk.z.so
)
set_target_properties(probenapi PROPERTIES BUILD_RPATH "$ORIGIN")
