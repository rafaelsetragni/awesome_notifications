# Standalone unit tests of the portable chat decorator, built against the
# core sources (monorepo layout: the core package is a sibling).
#   cmake -S desktop/awn_chat/tests -B build/awn_chat_tests
#   cmake --build build/awn_chat_tests --config Debug
#   ctest --test-dir build/awn_chat_tests -C Debug --output-on-failure
cmake_minimum_required(VERSION 3.14)
project(awn_chat_tests LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(AWN_CORE_PACKAGE "${CMAKE_CURRENT_SOURCE_DIR}/../../../../awesome_notifications")
include("${AWN_CORE_PACKAGE}/desktop/awn_core/awn_core.cmake")
include("${CMAKE_CURRENT_SOURCE_DIR}/../awn_chat.cmake")

add_executable(awn_chat_tests
  ${AWN_CORE_SOURCES}
  ${AWN_CHAT_SOURCES}
  chat_tests.cpp
)
target_include_directories(awn_chat_tests PRIVATE
  "${AWN_CORE_INCLUDE_DIR}"
  "${AWN_CORE_DIR}/tests"
  "${AWN_CHAT_INCLUDE_DIR}")
if(MSVC)
  target_compile_options(awn_chat_tests PRIVATE /W4 /WX /wd4100 /wd4251 /utf-8 /EHsc)
else()
  target_compile_options(awn_chat_tests PRIVATE -Wall -Wextra -Werror)
endif()

enable_testing()
add_test(NAME awn_chat_tests COMMAND awn_chat_tests)
