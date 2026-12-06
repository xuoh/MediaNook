#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <algorithm>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"
#include "utils.h"

namespace {

constexpr ULONG_PTR kCopyDataLaunchArgsMagic = 0x4D4E4F4B;  // 'MNOK'
constexpr UINT kWmTrayIcon = WM_APP + 0x420;
constexpr UINT kTrayIconId = 1;
constexpr UINT kTrayCmdShow = 40001;
constexpr UINT kTrayCmdPlayPause = 40002;
constexpr UINT kTrayCmdPrevious = 40003;
constexpr UINT kTrayCmdNext = 40004;
constexpr UINT kTrayCmdExit = 40005;

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int wide_len = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (wide_len <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(wide_len), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), wide_len);
  return out;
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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Accept Explorer folder drag-and-drop onto the top-level window.
  drop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.medianook/drop_files",
          &flutter::StandardMethodCodec::GetInstance());
  ::DragAcceptFiles(GetHandle(), TRUE);

  // Bridge Windows SMTC & WM_APPCOMMAND hardware media/navigation commands.
  smtc_bridge_ = std::make_unique<SmtcBridge>();
  smtc_bridge_->Initialize(GetHandle());

  system_controls_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.medianook/system_controls",
          &flutter::StandardMethodCodec::GetInstance());
  system_controls_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "updateMetadata") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args != nullptr && smtc_bridge_) {
            SmtcMetadata meta;
            auto read_bool = [&](const char* key) -> bool {
              auto it = args->find(flutter::EncodableValue(key));
              if (it != args->end()) {
                if (const auto* v = std::get_if<bool>(&it->second)) return *v;
              }
              return false;
            };
            auto read_string = [&](const char* key) -> std::string {
              auto it = args->find(flutter::EncodableValue(key));
              if (it != args->end()) {
                if (const auto* v = std::get_if<std::string>(&it->second)) {
                  return *v;
                }
              }
              return std::string();
            };
            meta.is_playing = read_bool("isPlaying");
            meta.is_video = read_bool("isVideo");
            meta.can_next = read_bool("canNext");
            meta.can_previous = read_bool("canPrevious");
            meta.title = read_string("title");
            meta.artist = read_string("artist");
            meta.album = read_string("album");
            meta.cover_path = read_string("coverPath");
            smtc_bridge_->UpdateMetadata(meta);
          }
          result->Success();
          return;
        }
        if (call.method_name() == "clearMetadata") {
          if (smtc_bridge_) {
            smtc_bridge_->ClearMetadata();
          }
          result->Success();
          return;
        }
        result->NotImplemented();
      });

  // Register Explorer TaskbarCreated message so the tray icon auto-recovers
  // if explorer.exe restarts.
  taskbar_created_message_ = ::RegisterWindowMessageW(L"TaskbarCreated");

  // Bridge single-instance CLI file forwarding & Windows system tray control.
  desktop_host_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.medianook/desktop_host",
          &flutter::StandardMethodCodec::GetInstance());
  desktop_host_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "updateTrayState") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args != nullptr) {
            auto read_bool = [&](const char* key, bool fallback) -> bool {
              auto it = args->find(flutter::EncodableValue(key));
              if (it != args->end()) {
                if (const auto* v = std::get_if<bool>(&it->second)) return *v;
              }
              return fallback;
            };
            auto read_string = [&](const flutter::EncodableMap& m,
                                   const char* key) -> std::string {
              auto it = m.find(flutter::EncodableValue(key));
              if (it != m.end()) {
                if (const auto* v = std::get_if<std::string>(&it->second)) {
                  return *v;
                }
              }
              return std::string();
            };

            tray_should_be_visible_ =
                read_bool("visible", tray_should_be_visible_);
            tray_is_playing_ = read_bool("isPlaying", tray_is_playing_);
            const std::string tip = read_string(*args, "tooltip");
            if (!tip.empty()) {
              tray_tooltip_ = Utf16FromUtf8(tip);
            }
            auto labels_it = args->find(flutter::EncodableValue("labels"));
            if (labels_it != args->end()) {
              if (const auto* labels =
                      std::get_if<flutter::EncodableMap>(&labels_it->second)) {
                auto apply_label = [&](const char* k, std::wstring& dst) {
                  const std::string s = read_string(*labels, k);
                  if (!s.empty()) dst = Utf16FromUtf8(s);
                };
                apply_label("show", tray_label_show_);
                apply_label("playPause", tray_label_play_pause_);
                apply_label("previous", tray_label_previous_);
                apply_label("next", tray_label_next_);
                apply_label("exit", tray_label_exit_);
              }
            }
            if (tray_should_be_visible_) {
              EnsureTrayIconAdded();
              UpdateTrayTooltip();
            } else {
              RemoveTrayIcon();
            }
          }
          result->Success();
          return;
        }
        if (call.method_name() == "hideToTray") {
          HideToTray();
          result->Success();
          return;
        }
        if (call.method_name() == "restoreFromTray") {
          RestoreFromTray();
          result->Success();
          return;
        }
        if (call.method_name() == "exitApp") {
          RemoveTrayIcon();
          result->Success();
          if (GetHandle() != nullptr) {
            ::DestroyWindow(GetHandle());
          }
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  if (tray_icon_handle_ != nullptr) {
    ::DestroyIcon(tray_icon_handle_);
    tray_icon_handle_ = nullptr;
  }
  if (smtc_bridge_) {
    smtc_bridge_->Shutdown();
    smtc_bridge_.reset();
  }
  desktop_host_channel_.reset();
  system_controls_channel_.reset();
  drop_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::DispatchSystemCommand(const char* command) {
  if (!system_controls_channel_ || command == nullptr) return;
  system_controls_channel_->InvokeMethod(
      "onSystemCommand",
      std::make_unique<flutter::EncodableValue>(std::string(command)));
}

void FlutterWindow::DispatchTrayAction(const char* action) {
  if (!desktop_host_channel_ || action == nullptr) return;
  desktop_host_channel_->InvokeMethod(
      "onTrayAction",
      std::make_unique<flutter::EncodableValue>(std::string(action)));
}

void FlutterWindow::EnsureTrayIconAdded() {
  if (tray_icon_added_ || GetHandle() == nullptr) return;
  if (tray_icon_handle_ == nullptr) {
    tray_icon_handle_ = static_cast<HICON>(::LoadImageW(
        ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
        ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
        LR_DEFAULTCOLOR));
  }
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = GetHandle();
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  nid.uCallbackMessage = kWmTrayIcon;
  nid.hIcon = tray_icon_handle_;
  const size_t copy_len =
      std::min<size_t>(tray_tooltip_.size(), std::size(nid.szTip) - 1);
  wcsncpy_s(nid.szTip, std::size(nid.szTip), tray_tooltip_.c_str(), copy_len);
  if (::Shell_NotifyIconW(NIM_ADD, &nid)) {
    tray_icon_added_ = true;
  }
}

void FlutterWindow::UpdateTrayTooltip() {
  if (!tray_icon_added_ || GetHandle() == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = GetHandle();
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_TIP;
  const size_t copy_len =
      std::min<size_t>(tray_tooltip_.size(), std::size(nid.szTip) - 1);
  wcsncpy_s(nid.szTip, std::size(nid.szTip), tray_tooltip_.c_str(), copy_len);
  ::Shell_NotifyIconW(NIM_MODIFY, &nid);
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_icon_added_ || GetHandle() == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = GetHandle();
  nid.uID = kTrayIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_icon_added_ = false;
}

void FlutterWindow::HideToTray() {
  tray_should_be_visible_ = true;
  EnsureTrayIconAdded();
  UpdateTrayTooltip();
  if (GetHandle() != nullptr) {
    ::ShowWindow(GetHandle(), SW_HIDE);
  }
}

void FlutterWindow::RestoreFromTray() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) return;
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  } else {
    ::ShowWindow(hwnd, SW_SHOW);
  }
  ::SetForegroundWindow(hwnd);
}

void FlutterWindow::ShowTrayContextMenu(HWND hwnd) {
  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) return;
  ::AppendMenuW(menu, MF_STRING, kTrayCmdShow, tray_label_show_.c_str());
  ::SetMenuDefaultItem(menu, kTrayCmdShow, FALSE);
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kTrayCmdPlayPause,
                tray_label_play_pause_.c_str());
  ::AppendMenuW(menu, MF_STRING, kTrayCmdPrevious,
                tray_label_previous_.c_str());
  ::AppendMenuW(menu, MF_STRING, kTrayCmdNext, tray_label_next_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kTrayCmdExit, tray_label_exit_.c_str());

  POINT pt{};
  ::GetCursorPos(&pt);
  ::SetForegroundWindow(hwnd);
  const UINT cmd = static_cast<UINT>(::TrackPopupMenuEx(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, pt.x, pt.y, hwnd,
      nullptr));
  ::PostMessageW(hwnd, WM_NULL, 0, 0);
  ::DestroyMenu(menu);

  switch (cmd) {
    case kTrayCmdShow:
      RestoreFromTray();
      DispatchTrayAction("showWindow");
      break;
    case kTrayCmdPlayPause:
      DispatchTrayAction("playPause");
      break;
    case kTrayCmdPrevious:
      DispatchTrayAction("previous");
      break;
    case kTrayCmdNext:
      DispatchTrayAction("next");
      break;
    case kTrayCmdExit:
      DispatchTrayAction("exit");
      break;
  }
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

  if (taskbar_created_message_ != 0 && message == taskbar_created_message_) {
    if (tray_should_be_visible_) {
      tray_icon_added_ = false;
      EnsureTrayIconAdded();
      UpdateTrayTooltip();
    }
    return 0;
  }

  switch (message) {
    case WM_COPYDATA: {
      const auto* cds = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (cds != nullptr && cds->dwData == kCopyDataLaunchArgsMagic &&
          cds->cbData > 0 && cds->cbData <= 1024 * 1024 &&
          cds->lpData != nullptr) {
        const std::string raw(static_cast<const char*>(cds->lpData),
                              cds->cbData);
        flutter::EncodableList paths;
        size_t start = 0;
        while (start <= raw.size()) {
          size_t nl = raw.find('\n', start);
          std::string part = nl == std::string::npos
                                 ? raw.substr(start)
                                 : raw.substr(start, nl - start);
          if (!part.empty() && part.back() == '\r') {
            part.pop_back();
          }
          if (!part.empty()) {
            paths.push_back(flutter::EncodableValue(part));
          }
          if (nl == std::string::npos) break;
          start = nl + 1;
        }
        RestoreFromTray();
        if (desktop_host_channel_ && !paths.empty()) {
          desktop_host_channel_->InvokeMethod(
              "onLaunchFiles",
              std::make_unique<flutter::EncodableValue>(std::move(paths)));
        }
        return TRUE;
      }
      break;
    }
    case kWmTrayIcon: {
      const UINT ev = LOWORD(lparam);
      if (ev == WM_LBUTTONUP || ev == WM_LBUTTONDBLCLK) {
        RestoreFromTray();
        DispatchTrayAction("showWindow");
      } else if (ev == WM_RBUTTONUP || ev == WM_CONTEXTMENU) {
        ShowTrayContextMenu(hwnd);
      }
      return 0;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_DROPFILES: {
      HDROP hdrop = reinterpret_cast<HDROP>(wparam);
      const UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
      flutter::EncodableList paths;
      for (UINT i = 0; i < count; ++i) {
        const UINT len = ::DragQueryFileW(hdrop, i, nullptr, 0);
        if (len == 0) continue;
        std::wstring buf(len + 1, L'\0');
        if (::DragQueryFileW(hdrop, i, buf.data(), len + 1) > 0) {
          buf.resize(len);
          std::string utf8 = Utf8FromUtf16(buf.c_str());
          if (!utf8.empty()) {
            paths.push_back(flutter::EncodableValue(utf8));
          }
        }
      }
      ::DragFinish(hdrop);
      if (drop_channel_ && !paths.empty()) {
        drop_channel_->InvokeMethod(
            "onFilesDropped",
            std::make_unique<flutter::EncodableValue>(std::move(paths)));
      }
      return 0;
    }
    case kWmSmtcCommand: {
      switch (static_cast<SmtcCommandId>(wparam)) {
        case SmtcCommandId::kPlay:
          DispatchSystemCommand("play");
          break;
        case SmtcCommandId::kPause:
          DispatchSystemCommand("pause");
          break;
        case SmtcCommandId::kStop:
          DispatchSystemCommand("stop");
          break;
        case SmtcCommandId::kNext:
          DispatchSystemCommand("next");
          break;
        case SmtcCommandId::kPrevious:
          DispatchSystemCommand("previous");
          break;
      }
      return 0;
    }
    case WM_APPCOMMAND: {
      const auto cmd = GET_APPCOMMAND_LPARAM(lparam);
      switch (cmd) {
        case APPCOMMAND_MEDIA_PLAY_PAUSE:
          DispatchSystemCommand("playPause");
          return TRUE;
        case APPCOMMAND_MEDIA_PLAY:
          DispatchSystemCommand("play");
          return TRUE;
        case APPCOMMAND_MEDIA_PAUSE:
          DispatchSystemCommand("pause");
          return TRUE;
        case APPCOMMAND_MEDIA_STOP:
          DispatchSystemCommand("stop");
          return TRUE;
        case APPCOMMAND_MEDIA_NEXTTRACK:
          DispatchSystemCommand("next");
          return TRUE;
        case APPCOMMAND_MEDIA_PREVIOUSTRACK:
          DispatchSystemCommand("previous");
          return TRUE;
        case APPCOMMAND_BROWSER_BACKWARD:
          DispatchSystemCommand("navigateBack");
          return TRUE;
        case APPCOMMAND_BROWSER_FORWARD:
          DispatchSystemCommand("navigateForward");
          return TRUE;
      }
      break;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
