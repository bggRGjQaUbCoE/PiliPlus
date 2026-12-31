#include "flutter_window.h"

#include <dwmapi.h>
#include <dxgi1_6.h>
#include <flutter/standard_method_codec.h>
#include <wrl/client.h>

#include <cstdint>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr const wchar_t kHdrHostClassName[] = L"PILIPLUS_EMBEDDED_HDR_HOST";
bool g_hdr_host_class_registered = false;

enum WindowCompositionAttrib : int {
  kWcaAccentPolicy = 19,
};

enum AccentState : int {
  kAccentDisabled = 0,
  kAccentEnableTransparentGradient = 2,
};

struct AccentPolicy {
  AccentState accent_state;
  DWORD accent_flags;
  DWORD gradient_color;
  DWORD animation_id;
};

struct WindowCompositionAttribData {
  WindowCompositionAttrib attrib;
  PVOID data;
  SIZE_T data_size;
};

using SetWindowCompositionAttributeFn =
    BOOL(WINAPI*)(HWND, WindowCompositionAttribData*);

SetWindowCompositionAttributeFn GetSetWindowCompositionAttribute() {
  static SetWindowCompositionAttributeFn fn = []() {
    HMODULE user32 = GetModuleHandleW(L"user32.dll");
    return user32 ? reinterpret_cast<SetWindowCompositionAttributeFn>(
                        GetProcAddress(user32, "SetWindowCompositionAttribute"))
                  : nullptr;
  }();
  return fn;
}

LRESULT CALLBACK HdrHostWndProc(HWND hwnd,
                                UINT message,
                                WPARAM wparam,
                                LPARAM lparam) noexcept {
  switch (message) {
    case WM_NCHITTEST:
      return HTTRANSPARENT;
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
  }
  return DefWindowProc(hwnd, message, wparam, lparam);
}

void EnsureHdrHostClassRegistered() {
  if (g_hdr_host_class_registered) return;
  WNDCLASSW wc = {};
  wc.style = CS_HREDRAW | CS_VREDRAW;
  wc.lpfnWndProc = HdrHostWndProc;
  wc.hInstance = GetModuleHandle(nullptr);
  wc.hbrBackground = static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH));
  wc.lpszClassName = kHdrHostClassName;
  if (RegisterClassW(&wc) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
    g_hdr_host_class_registered = true;
  }
}

int GetIntArg(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return 0;
  if (const auto* v = std::get_if<int32_t>(&it->second)) return *v;
  if (const auto* v = std::get_if<int64_t>(&it->second)) {
    return static_cast<int>(*v);
  }
  if (const auto* v = std::get_if<double>(&it->second)) {
    return static_cast<int>(*v);
  }
  return 0;
}

bool GetBoolArg(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return false;
  if (const auto* v = std::get_if<bool>(&it->second)) return *v;
  return false;
}

flutter::EncodableMap QueryMonitorHdrInfo(HWND hwnd) {
  bool hdr_enabled = false;
  double max_luminance = 0.0;
  double max_full_frame_luminance = 0.0;
  double min_luminance = 0.0;

  HMONITOR target_monitor =
      hwnd ? MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST) : nullptr;
  Microsoft::WRL::ComPtr<IDXGIFactory1> factory;
  if (SUCCEEDED(CreateDXGIFactory1(IID_PPV_ARGS(&factory)))) {
    for (UINT adapter_index = 0;; ++adapter_index) {
      Microsoft::WRL::ComPtr<IDXGIAdapter1> adapter;
      if (factory->EnumAdapters1(adapter_index, &adapter) ==
          DXGI_ERROR_NOT_FOUND) {
        break;
      }
      for (UINT output_index = 0;; ++output_index) {
        Microsoft::WRL::ComPtr<IDXGIOutput> output;
        if (adapter->EnumOutputs(output_index, &output) ==
            DXGI_ERROR_NOT_FOUND) {
          break;
        }
        Microsoft::WRL::ComPtr<IDXGIOutput6> output6;
        if (FAILED(output.As(&output6))) {
          continue;
        }
        DXGI_OUTPUT_DESC1 desc1 = {};
        if (FAILED(output6->GetDesc1(&desc1))) {
          continue;
        }
        if (target_monitor == nullptr || desc1.Monitor == target_monitor) {
          hdr_enabled =
              desc1.ColorSpace == DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020;
          max_luminance = static_cast<double>(desc1.MaxLuminance);
          max_full_frame_luminance =
              static_cast<double>(desc1.MaxFullFrameLuminance);
          min_luminance = static_cast<double>(desc1.MinLuminance);
          goto done;
        }
      }
    }
  }

done:
  return flutter::EncodableMap{
      {flutter::EncodableValue("hdrEnabled"),
       flutter::EncodableValue(hdr_enabled)},
      {flutter::EncodableValue("maxLuminance"),
       flutter::EncodableValue(max_luminance)},
      {flutter::EncodableValue("maxFullFrameLuminance"),
       flutter::EncodableValue(max_full_frame_luminance)},
      {flutter::EncodableValue("minLuminance"),
       flutter::EncodableValue(min_luminance)},
  };
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

HWND FlutterWindow::EnsureHdrHostWindow() {
  if (hdr_host_hwnd_ && IsWindow(hdr_host_hwnd_)) {
    return hdr_host_hwnd_;
  }
  EnsureHdrHostClassRegistered();
  // Create an unowned borderless popup so Win32 allows placing it strictly
  // BEHIND PiliPlus in top-level Z-order (owned windows are forced above
  // their owner). WS_EX_TOOLWINDOW keeps it out of Taskbar and Alt+Tab.
  hdr_host_hwnd_ = CreateWindowExW(
      WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT,
      kHdrHostClassName, L"", WS_POPUP | WS_DISABLED, 0, 0, 1, 1, nullptr,
      nullptr, GetModuleHandle(nullptr), nullptr);
  if (hdr_host_hwnd_) {
    BOOL disable_transitions = TRUE;
    DwmSetWindowAttribute(hdr_host_hwnd_, DWMWA_TRANSITIONS_FORCEDISABLED,
                          &disable_transitions, sizeof(disable_transitions));
#ifdef DWMWA_WINDOW_CORNER_PREFERENCE
    DWM_WINDOW_CORNER_PREFERENCE no_round = DWMWCP_DONOTROUND;
    DwmSetWindowAttribute(hdr_host_hwnd_, DWMWA_WINDOW_CORNER_PREFERENCE,
                          &no_round, sizeof(no_round));
#endif
    ShowWindow(hdr_host_hwnd_, SW_HIDE);
  }
  return hdr_host_hwnd_;
}

void FlutterWindow::SetGlassBackdrop(bool enabled, bool force) {
  if (!force && glass_backdrop_enabled_ == enabled) return;
  HWND parent = GetHandle();
  if (!parent) return;
  LONG_PTR style = GetWindowLongPtr(parent, GWL_STYLE);
  bool has_caption = (style & WS_CAPTION) != 0;
  // On Windows 11, DwmExtendFrameIntoClientArea(-1) on a WS_OVERLAPPEDWINDOW
  // with WS_CAPTION fills alpha=0 pixels with opaque black. Use
  // ACCENT_ENABLE_TRANSPARENTGRADIENT (exact flutter_acrylic transparent mode)
  // with zero margins in windowed/maximized mode, and {-1} margins in
  // borderless fullscreen.
  MARGINS margins =
      (enabled && !has_caption) ? MARGINS{-1, -1, -1, -1} : MARGINS{0, 0, 0, 0};
  DwmExtendFrameIntoClientArea(parent, &margins);
  if (auto set_wca = GetSetWindowCompositionAttribute()) {
    AccentPolicy accent = {
        enabled ? kAccentEnableTransparentGradient : kAccentDisabled,
        2,
        0x00000000,
        0,
    };
    WindowCompositionAttribData data = {
        kWcaAccentPolicy,
        &accent,
        sizeof(accent),
    };
    set_wca(parent, &data);
  }
  glass_backdrop_enabled_ = enabled;
}

void FlutterWindow::SyncHdrHostPosition() {
  if (!hdr_host_hwnd_ || !IsWindow(hdr_host_hwnd_)) return;
  HWND parent = GetHandle();
  if (!hdr_host_visible_ || !parent || !IsWindowVisible(parent) ||
      IsIconic(parent) || hdr_rect_w_ <= 0 || hdr_rect_h_ <= 0) {
    ShowWindow(hdr_host_hwnd_, SW_HIDE);
    return;
  }
  RECT client = GetClientArea();
  int client_w = client.right - client.left;
  int client_h = client.bottom - client.top;
  int x = hdr_rect_x_;
  int y = hdr_rect_y_;
  int w = hdr_rect_w_;
  int h = hdr_rect_h_;
  if (client_w > 0 && client_h > 0) {
    if (x < 0) {
      w += x;
      x = 0;
    }
    if (y < 0) {
      h += y;
      y = 0;
    }
    if (x + w > client_w) {
      w = client_w - x;
    }
    if (y + h > client_h) {
      h = client_h - y;
    }
  }
  if (w <= 0 || h <= 0) {
    ShowWindow(hdr_host_hwnd_, SW_HIDE);
    return;
  }
  POINT origin = {x, y};
  ClientToScreen(parent, &origin);
  SetWindowPos(hdr_host_hwnd_, parent, origin.x, origin.y, w, h,
               SWP_NOACTIVATE | SWP_SHOWWINDOW);
}

void FlutterWindow::UpdateHdrHostRect(int x,
                                      int y,
                                      int width,
                                      int height,
                                      bool visible) {
  hdr_rect_x_ = x;
  hdr_rect_y_ = y;
  hdr_rect_w_ = width;
  hdr_rect_h_ = height;
  if (!visible || width <= 0 || height <= 0) {
    HideHdrHostWindow();
    SetGlassBackdrop(false);
    return;
  }
  if (!EnsureHdrHostWindow()) return;
  SetGlassBackdrop(true, /*force=*/true);
  hdr_host_visible_ = true;
  SyncHdrHostPosition();
}

void FlutterWindow::HideHdrHostWindow() {
  if (hdr_host_hwnd_ && IsWindow(hdr_host_hwnd_)) {
    ShowWindow(hdr_host_hwnd_, SW_HIDE);
  }
  hdr_host_visible_ = false;
}

void FlutterWindow::RegisterHdrChannel() {
  hdr_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.example.piliplus/windows_hdr",
          &flutter::StandardMethodCodec::GetInstance());
  hdr_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "getDisplayHdrInfo") {
          result->Success(
              flutter::EncodableValue(QueryMonitorHdrInfo(GetHandle())));
        } else if (call.method_name() == "ensureHdrHost") {
          HWND host = EnsureHdrHostWindow();
          result->Success(flutter::EncodableValue(
              static_cast<int64_t>(reinterpret_cast<intptr_t>(host))));
        } else if (call.method_name() == "setHdrRect") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (!args) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          UpdateHdrHostRect(GetIntArg(*args, "x"), GetIntArg(*args, "y"),
                            GetIntArg(*args, "width"),
                            GetIntArg(*args, "height"),
                            GetBoolArg(*args, "visible"));
          result->Success(flutter::EncodableValue(true));
        } else if (call.method_name() == "hideHdrHost") {
          HideHdrHostWindow();
          SetGlassBackdrop(false);
          result->Success(flutter::EncodableValue(true));
        } else if (call.method_name() == "setGlassBackdrop") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          SetGlassBackdrop(args ? GetBoolArg(*args, "enabled") : false);
          result->Success(flutter::EncodableValue(true));
        } else {
          result->NotImplemented();
        }
      });
}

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
  RegisterHdrChannel();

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
  hdr_channel_.reset();
  if (hdr_host_hwnd_ && IsWindow(hdr_host_hwnd_)) {
    DestroyWindow(hdr_host_hwnd_);
    hdr_host_hwnd_ = nullptr;
  }
  hdr_host_visible_ = false;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  LRESULT result_value = 0;
  bool handled = false;
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    if (std::optional<LRESULT> result =
            flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                          lparam)) {
      result_value = *result;
      handled = true;
    }
  }

  if (!handled) {
    switch (message) {
      case WM_FONTCHANGE:
        flutter_controller_->engine()->ReloadSystemFonts();
        break;
      case WM_ERASEBKGND:
        if (glass_backdrop_enabled_) {
          return 1;
        }
        break;
    }
    result_value = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
  }

  switch (message) {
    case WM_STYLECHANGED:
    case WM_DWMCOMPOSITIONCHANGED:
      if (glass_backdrop_enabled_) {
        SetGlassBackdrop(true, /*force=*/true);
      }
      SyncHdrHostPosition();
      break;
    case WM_WINDOWPOSCHANGED:
    case WM_MOVE:
    case WM_SIZE:
    case WM_SHOWWINDOW:
    case WM_ACTIVATE:
    case WM_EXITSIZEMOVE:
      if (glass_backdrop_enabled_ &&
          (message == WM_SIZE || message == WM_WINDOWPOSCHANGED)) {
        SetGlassBackdrop(true, /*force=*/true);
      }
      SyncHdrHostPosition();
      break;
  }

  return result_value;
}
