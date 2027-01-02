#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void RegisterHdrChannel();
  HWND EnsureHdrHostWindow();
  void UpdateHdrHostRect(int x, int y, int width, int height, bool visible);
  void SyncHdrHostPosition();
  void HideHdrHostWindow();
  void SetGlassBackdrop(bool enabled, bool force = false);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> hdr_channel_;
  HWND hdr_host_hwnd_ = nullptr;
  int hdr_rect_x_ = 0;
  int hdr_rect_y_ = 0;
  int hdr_rect_w_ = 0;
  int hdr_rect_h_ = 0;
  bool hdr_host_visible_ = false;
  bool glass_backdrop_enabled_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
