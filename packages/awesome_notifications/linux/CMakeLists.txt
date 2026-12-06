# The Flutter tooling requires that developers have CMake 3.10 or later
# installed. You should not increase this version, as doing so will cause
# the plugin to fail to compile for some customers of the plugin.
cmake_minimum_required(VERSION 3.10)

# Project-level configuration.
set(PROJECT_NAME "awesome_notifications")
project(${PROJECT_NAME} LANGUAGES CXX)

# This value is used when generating builds using this plugin, so it must
# not be changed.
set(PLUGIN_NAME "awesome_notifications_plugin")

# The portable desktop core (shared with Windows), compiled into this plugin.
include("${CMAKE_CURRENT_SOURCE_DIR}/../desktop/awn_core/awn_core.cmake")

# Any new source files that you add to the plugin should be added here.
list(APPEND PLUGIN_SOURCES
  "awesome_notifications_plugin.cc"
  "src/freedesktop_presenter.cc"
  "src/freedesktop_server.cc"
  "src/glib_dispatcher.cc"
  "src/image_resolver.cc"
  "src/keeper_process.cc"
  "src/linux_platform.cc"
  "src/missed_events.cc"
  "src/notification_keeper.cc"
  "src/schedule_file.cc"
  "src/schedule_rules.cc"
  ${AWN_CORE_SOURCES}
)

# Define the plugin library target. Its name must not be changed (see comment
# on PLUGIN_NAME above).
add_library(${PLUGIN_NAME} SHARED
  ${PLUGIN_SOURCES}
)

# Apply a standard set of build settings that are configured in the
# application-level CMakeLists.txt. This can be removed for plugins that want
# full control over build settings.
apply_standard_settings(${PLUGIN_NAME})

# Symbols are hidden by default to reduce the chance of accidental conflicts
# between plugins. This should not be removed; any symbols that should be
# exported should be explicitly exported with the FLUTTER_PLUGIN_EXPORT macro.
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
# The core's classes (AWN_API) are exported so decorator plugins that link
# this target share its registries.
target_compile_definitions(${PLUGIN_NAME}
  PRIVATE FLUTTER_PLUGIN_IMPL AWN_BUILDING_CORE
  INTERFACE AWN_USING_CORE)

# Source include directories and library dependencies. libcurl is loaded at
# run time (dlopen), so it is not a build dependency.
target_include_directories(${PLUGIN_NAME}
  PUBLIC "${AWN_CORE_INCLUDE_DIR}"
  INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include"
  PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)
target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::GTK ${CMAKE_DL_LIBS})

# Flutter 3.50 exports part of its own unwinder (_Unwind_*) from
# libflutter_linux_gtk.so, which loads before libgcc_s: every C++ throw then
# aborts the app, even one caught right away (flutter/flutter#196402). The
# app is linked to libgcc_s ahead of the engine, so the system unwinder wins
# the lookup again. Link options come before every library on the link line,
# and the app's executable (BINARY_NAME) exists before its plugins are added.
# Harmless on engines that hide those symbols.
if(DEFINED BINARY_NAME AND TARGET ${BINARY_NAME})
  target_link_options(${BINARY_NAME} BEFORE PRIVATE
    "LINKER:--push-state,--no-as-needed,-lgcc_s,--pop-state")
endif()

# List of absolute paths to libraries that should be bundled with the plugin.
# This list could contain prebuilt libraries, or libraries created by an
# external build triggered from this build file.
set(awesome_notifications_bundled_libraries
  ""
  PARENT_SCOPE
)

# === Tests ===
# These unit tests can be run from a terminal after building the example.

# Only enable test builds when building the example (which sets this variable)
# so that plugin clients aren't building the tests.
if (${include_${PROJECT_NAME}_tests})
if(${CMAKE_VERSION} VERSION_LESS "3.11.0")
message("Unit tests require CMake 3.11.0 or later")
else()
set(TEST_RUNNER "${PROJECT_NAME}_test")
enable_testing()

# Add the Google Test dependency.
include(FetchContent)
FetchContent_Declare(
  googletest
  URL https://github.com/google/googletest/archive/release-1.11.0.zip
)
# Prevent overriding the parent project's compiler/linker settings
set(gtest_force_shared_crt ON CACHE BOOL "" FORCE)
# Disable install commands for gtest so it doesn't end up in the bundle.
set(INSTALL_GTEST OFF CACHE BOOL "Disable installation of googletest" FORCE)

FetchContent_MakeAvailable(googletest)

# The plugin's exported API is not very useful for unit testing, so build the
# sources directly into the test binary rather than using the shared library.
add_executable(${TEST_RUNNER}
  test/awesome_notifications_plugin_test.cc
  ${PLUGIN_SOURCES}
)
apply_standard_settings(${TEST_RUNNER})
target_include_directories(${TEST_RUNNER} PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}" "${AWN_CORE_INCLUDE_DIR}")
target_link_libraries(${TEST_RUNNER} PRIVATE flutter)
target_link_libraries(${TEST_RUNNER} PRIVATE PkgConfig::GTK ${CMAKE_DL_LIBS})
target_link_libraries(${TEST_RUNNER} PRIVATE gtest_main gmock)

# Enable automatic test discovery.
include(GoogleTest)
gtest_discover_tests(${TEST_RUNNER})

endif()  # CMake version check
endif()  # include_${PROJECT_NAME}_tests