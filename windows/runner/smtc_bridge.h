#ifndef RUNNER_SMTC_BRIDGE_H_
#define RUNNER_SMTC_BRIDGE_H_

#include <windows.h>

#include <memory>
#include <string>

// Custom Win32 message posted back to the Flutter window UI thread whenever
// Windows 10/11 System Media Transport Controls (SMTC) raises ButtonPressed.
constexpr UINT kWmSmtcCommand = WM_APP + 0x41;

enum class SmtcCommandId : WPARAM {
  kPlay = 1,
  kPause = 2,
  kStop = 3,
  kNext = 4,
  kPrevious = 5,
};

struct SmtcMetadata {
  bool is_playing = false;
  bool is_video = false;
  bool can_next = false;
  bool can_previous = false;
  std::string title;
  std::string artist;
  std::string album;
  std::string cover_path;
};

// Lightweight WinRT ABI bridge for Windows 10/11 System Media Transport
// Controls (volume/quick-settings flyout, lock screen, Bluetooth & hardware
// media keys). Pure HRESULT-based (zero C++ exceptions).
class SmtcBridge {
 public:
  SmtcBridge();
  ~SmtcBridge();

  SmtcBridge(const SmtcBridge&) = delete;
  SmtcBridge& operator=(const SmtcBridge&) = delete;

  bool Initialize(HWND hwnd);
  void Shutdown();

  void UpdateMetadata(const SmtcMetadata& metadata);
  void ClearMetadata();

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_SMTC_BRIDGE_H_
