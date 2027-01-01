#include "flutter_window.h"

#include <windows.h>

#include <optional>
#include <string>
#include <utility>
#include <variant>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kValueName[] = L"PiliPlus";
constexpr wchar_t kStartupArgument[] = L" --startup";

// 旧版安装器的 launchAtStartup 任务创建的是启动文件夹快捷方式
// （%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\PiliPlus.lnk）。
// 应用内开关需要同时识别并清理它，否则关掉开关后仍会被该快捷方式拉起。
std::wstring LegacyStartupShortcutPath() {
  wchar_t appdata[MAX_PATH] = {0};
  const DWORD length =
      ::GetEnvironmentVariableW(L"APPDATA", appdata, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) {
    return {};
  }
  return std::wstring(appdata) +
         L"\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\PiliPlus.lnk";
}

void RemoveLegacyStartupShortcut() {
  const std::wstring path = LegacyStartupShortcutPath();
  if (!path.empty()) {
    ::DeleteFileW(path.c_str());
  }
}

bool HasLegacyStartupShortcut() {
  const std::wstring path = LegacyStartupShortcutPath();
  if (path.empty()) {
    return false;
  }
  const DWORD attributes = ::GetFileAttributesW(path.c_str());
  return attributes != INVALID_FILE_ATTRIBUTES &&
         (attributes & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  method_channel_ = std::make_unique<
      flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(),
      "com.example.piliplus/window", &flutter::StandardMethodCodec::GetInstance());
  method_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        this->HandleMethodCall(call, std::move(result));
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // flutter_controller_->engine()->SetNextFrameCallback([&]() {
  //   this->Show();
  // });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  method_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (method_call.method_name() == "setAutoStart") {
    const auto* arguments = method_call.arguments();
    if (arguments == nullptr || !std::holds_alternative<bool>(*arguments)) {
      result->Error("invalid_arguments", "expected a boolean argument");
      return;
    }
    SetAutoStart(std::get<bool>(*arguments));
    result->Success();
    return;
  }
  if (method_call.method_name() == "isAutoStartEnabled") {
    result->Success(flutter::EncodableValue(IsAutoStartEnabled()));
    return;
  }
  result->NotImplemented();
}

void FlutterWindow::SetAutoStart(bool enabled) {
  // HKCU 不需要管理员权限；写成 HKCU 的项也会出现在任务管理器的
  // 「启动应用」列表里，用户可以自行禁用。
  if (enabled) {
    HKEY key = nullptr;
    if (::RegCreateKeyExW(HKEY_CURRENT_USER, kRunKey, 0, nullptr,
                          REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr,
                          &key, nullptr) != ERROR_SUCCESS) {
      return;
    }
    // 启动时静默进入托盘，不弹主窗口。
    wchar_t exe_path[MAX_PATH] = {0};
    const DWORD length = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
    bool written = false;
    if (length > 0 && length < MAX_PATH) {
      const std::wstring command =
          L"\"" + std::wstring(exe_path) + L"\"" + kStartupArgument;
      written = ::RegSetValueExW(
                    key, kValueName, 0, REG_SZ,
                    reinterpret_cast<const BYTE*>(command.c_str()),
                    static_cast<DWORD>((command.size() + 1) *
                                       sizeof(wchar_t))) == ERROR_SUCCESS;
    }
    ::RegCloseKey(key);
    if (written) {
      // 统一走注册表启动项，移除旧版安装器创建的快捷方式，避免重复启动。
      RemoveLegacyStartupShortcut();
    }
    return;
  }

  HKEY key = nullptr;
  if (::RegOpenKeyExW(HKEY_CURRENT_USER, kRunKey, 0, KEY_SET_VALUE, &key) ==
      ERROR_SUCCESS) {
    ::RegDeleteValueW(key, kValueName);
    ::RegCloseKey(key);
  }
  RemoveLegacyStartupShortcut();
}

bool FlutterWindow::IsAutoStartEnabled() {
  HKEY key = nullptr;
  bool enabled = false;
  if (::RegOpenKeyExW(HKEY_CURRENT_USER, kRunKey, 0, KEY_QUERY_VALUE, &key) ==
      ERROR_SUCCESS) {
    wchar_t buffer[1024] = {0};
    DWORD size = sizeof(buffer);
    DWORD type = 0;
    const LSTATUS status =
        ::RegQueryValueExW(key, kValueName, nullptr, &type,
                          reinterpret_cast<LPBYTE>(buffer), &size);
    enabled = status == ERROR_SUCCESS && type == REG_SZ &&
              buffer[0] != L'\0';
    ::RegCloseKey(key);
  }
  return enabled || HasLegacyStartupShortcut();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
