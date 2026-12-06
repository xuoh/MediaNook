#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include "smtc_bridge.h"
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
  void DispatchSystemCommand(const char* command);
  void DispatchTrayAction(const char* action);
  void EnsureTrayIconAdded();
  void UpdateTrayTooltip();
  void RemoveTrayIcon();
  void HideToTray();
  void RestoreFromTray();
  void ShowTrayContextMenu(HWND hwnd);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Native WM_DROPFILES channel forwarding dropped folder paths to Dart.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      drop_channel_;

  // Native channel bridging Windows SMTC & WM_APPCOMMAND media/nav keys.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      system_controls_channel_;

  // Native channel bridging single-instance CLI forwarding & system tray.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      desktop_host_channel_;

  // Windows 10/11 System Media Transport Controls bridge.
  std::unique_ptr<SmtcBridge> smtc_bridge_;

  // System tray state & localized labels.
  UINT taskbar_created_message_ = 0;
  bool tray_icon_added_ = false;
  bool tray_should_be_visible_ = false;
  bool tray_is_playing_ = false;
  HICON tray_icon_handle_ = nullptr;
  std::wstring tray_tooltip_ = L"MediaNook";
  std::wstring tray_label_show_ = L"Show MediaNook";
  std::wstring tray_label_play_pause_ = L"Play / Pause";
  std::wstring tray_label_previous_ = L"Previous";
  std::wstring tray_label_next_ = L"Next";
  std::wstring tray_label_exit_ = L"Exit MediaNook";
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
