#include "flutter_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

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

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter::MethodChannel<> player_keyboard(
      flutter_controller_->engine()->messenger(), "piliplus/player_keyboard",
      &flutter::StandardMethodCodec::GetInstance());
  player_keyboard.SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() != "setActive") {
      result->NotImplemented();
      return;
    }
    const auto* active = std::get_if<bool>(call.arguments());
    if (!active) {
      result->Error("invalid-argument", "Expected a bool.");
      return;
    }
    if (!SetPlayerImeDetached(*active)) {
      result->Error("ime-context", "Failed to update the window IME context.");
      return;
    }
    result->Success();
  });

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
  if (flutter_controller_) {
    SetPlayerImeDetached(false);
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

bool FlutterWindow::SetPlayerImeDetached(bool detached) {
  if (detached == player_ime_context_.has_value()) {
    return true;
  }
  HWND view = flutter_controller_->view()->GetNativeWindow();
  if (detached) {
    // Let Windows deliver shortcut keys while preserving the user's IME mode.
    HIMC context = ImmGetContext(view);
    if (context) {
      ImmReleaseContext(view, context);
    }
    if (!ImmAssociateContextEx(view, nullptr, 0)) {
      return false;
    }
    player_ime_context_ = context;
  } else {
    if (!ImmAssociateContextEx(view, *player_ime_context_, 0)) {
      return false;
    }
    player_ime_context_.reset();
  }
  return true;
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
