# The Flutter tooling requires that developers have a version of Visual Studio
# installed that includes CMake 3.14 or later. You should not increase this
# version, as doing so will cause the plugin to fail to compile for some
# customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# Project-level configuration.
set(PROJECT_NAME "awesome_notifications_wns")
project(${PROJECT_NAME} LANGUAGES CXX)

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# This value is used when generating builds using this plugin, so it must
# not be changed
set(PLUGIN_NAME "awesome_notifications_wns_plugin")

# --- Windows App SDK -----------------------------------------------------------
# WNS for unpackaged apps (Flutter's) is in the Windows App SDK. Its packages
# are downloaded from nuget.org at configure time, once per build folder:
#  - Microsoft.WindowsAppSDK.Foundation: the push API metadata, the
#    bootstrapper (header, import library and DLL);
#  - Microsoft.Windows.CppWinRT: cppwinrt.exe, which generates the C++
#    projection of that metadata (and of the Windows SDK, so every winrt/
#    header of this plugin comes from the same C++/WinRT version).
set(AWN_WNS_WINDOWS_APP_SDK_VERSION "2.7.0")
set(AWN_WNS_CPPWINRT_VERSION "2.0.250303.1")
set(AWN_WNS_NUGET_DIR "${CMAKE_CURRENT_BINARY_DIR}/nuget")

function(awn_wns_nuget id version out_dir)
  string(TOLOWER "${id}" lower)
  set(dir "${AWN_WNS_NUGET_DIR}/${id}.${version}")
  if(NOT EXISTS "${dir}/.extracted")
    set(archive "${AWN_WNS_NUGET_DIR}/${id}.${version}.nupkg")
    message(STATUS "awesome_notifications_wns: downloading ${id} ${version}")
    file(DOWNLOAD
      "https://api.nuget.org/v3-flatcontainer/${lower}/${version}/${lower}.${version}.nupkg"
      "${archive}" STATUS status TLS_VERIFY ON)
    list(GET status 0 code)
    if(NOT code EQUAL 0)
      message(FATAL_ERROR "awesome_notifications_wns: could not download ${id} ${version}: ${status}")
    endif()
    file(MAKE_DIRECTORY "${dir}")
    execute_process(COMMAND "${CMAKE_COMMAND}" -E tar xf "${archive}"
      WORKING_DIRECTORY "${dir}" RESULT_VARIABLE result)
    if(NOT result EQUAL 0)
      message(FATAL_ERROR "awesome_notifications_wns: could not extract ${id} ${version}")
    endif()
    file(WRITE "${dir}/.extracted" "")
  endif()
  set(${out_dir} "${dir}" PARENT_SCOPE)
endfunction()

awn_wns_nuget(Microsoft.WindowsAppSDK.Foundation ${AWN_WNS_WINDOWS_APP_SDK_VERSION} AWN_WNS_FOUNDATION)
awn_wns_nuget(Microsoft.Windows.CppWinRT ${AWN_WNS_CPPWINRT_VERSION} AWN_WNS_CPPWINRT)

if(CMAKE_GENERATOR_PLATFORM MATCHES "ARM64" OR CMAKE_SYSTEM_PROCESSOR MATCHES "ARM64")
  set(AWN_WNS_ARCH "arm64")
else()
  set(AWN_WNS_ARCH "x64")
endif()

set(AWN_WNS_PROJECTION "${CMAKE_CURRENT_BINARY_DIR}/winrt_projection")
if(NOT EXISTS "${AWN_WNS_PROJECTION}/winrt/Microsoft.Windows.PushNotifications.h")
  message(STATUS "awesome_notifications_wns: generating the C++/WinRT projection")
  execute_process(
    COMMAND "${AWN_WNS_CPPWINRT}/bin/cppwinrt.exe"
      -input sdk
      -input "${AWN_WNS_FOUNDATION}/metadata/Microsoft.Windows.PushNotifications.winmd"
      -input "${AWN_WNS_FOUNDATION}/metadata/Microsoft.Windows.AppLifecycle.winmd"
      -output "${AWN_WNS_PROJECTION}"
    RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE output)
  if(NOT result EQUAL 0)
    message(FATAL_ERROR "awesome_notifications_wns: cppwinrt failed: ${output}")
  endif()
endif()
# ------------------------------------------------------------------------------

list(APPEND PLUGIN_SOURCES
  "awesome_notifications_wns_plugin.cpp"
  "awesome_notifications_wns_plugin.h"
)

# Define the plugin library target. Its name must not be changed (see comment
# on PLUGIN_NAME above).
add_library(${PLUGIN_NAME} SHARED
  "include/awesome_notifications_wns/awesome_notifications_wns_plugin_c_api.h"
  "awesome_notifications_wns_plugin_c_api.cpp"
  ${PLUGIN_SOURCES}
)

# Apply a standard set of build settings that are configured in the
# application-level CMakeLists.txt. This can be removed for plugins that want
# full control over build settings.
apply_standard_settings(${PLUGIN_NAME})
# C++/WinRT: C++20 (in C++17 mode it falls back to <experimental/coroutine>,
# which current MSVC refuses) and conformance mode; the generated projection
# comes before the Windows SDK's own winrt/ headers.
target_compile_features(${PLUGIN_NAME} PRIVATE cxx_std_20)
target_compile_options(${PLUGIN_NAME} PRIVATE /permissive- /bigobj)
target_include_directories(${PLUGIN_NAME} BEFORE PRIVATE
  "${AWN_WNS_PROJECTION}"
  "${AWN_WNS_FOUNDATION}/include")

# Symbols are hidden by default to reduce the chance of accidental conflicts
# between plugins. This should not be removed; any symbols that should be
# exported should be explicitly exported with the FLUTTER_PLUGIN_EXPORT macro.
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

# Source include directories and library dependencies. Add any plugin-specific
# dependencies here.
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
# The core's header-only helpers (the platform thread); nothing is linked.
target_include_directories(${PLUGIN_NAME} PRIVATE
  "$<TARGET_PROPERTY:awesome_notifications_plugin,INTERFACE_INCLUDE_DIRECTORIES>")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter flutter_wrapper_plugin windowsapp shell32 ole32
  "${AWN_WNS_FOUNDATION}/lib/native/${AWN_WNS_ARCH}/Microsoft.WindowsAppRuntime.Bootstrap.lib")

# The bootstrapper ships next to the app (it finds the Windows App Runtime).
set(awesome_notifications_wns_bundled_libraries
  "${AWN_WNS_FOUNDATION}/runtimes/win-${AWN_WNS_ARCH}/native/Microsoft.WindowsAppRuntime.Bootstrap.dll"
  PARENT_SCOPE
)
