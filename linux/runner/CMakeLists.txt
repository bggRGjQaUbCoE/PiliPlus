cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "main.cc"
  "my_application.cc"
  "plugins/linux_context_menu.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID.
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Add dependency libraries. Add any application-specific dependencies here.
# Flutter 3.50 的引擎 libflutter_linux_gtk.so 导出了 _Unwind_RaiseException/_Unwind_Resume；
# libmpv 的 LuaJIT 用外部 unwinder，会解析到 Flutter 自带的那份 ⇒ 在 lua/stats 线程展开时 SIGSEGV
# （3.47.9 引擎不导出这两个符号，所以只有升级后才复现）。把 libgcc_s 排到 DT_NEEDED 首位即可让
# LuaJIT 找回系统 unwinder；实测最小复现 3.50.2 由必崩变为正常播放。
target_link_libraries(${BINARY_NAME} PRIVATE gcc_s flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
