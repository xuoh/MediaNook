#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr wchar_t kSingleInstanceMutexName[] =
    L"Local\\MediaNook_SingleInstance_Mutex_v1";
constexpr ULONG_PTR kCopyDataLaunchArgsMagic = 0x4D4E4F4B;  // 'MNOK'

bool IsDetachedSubWindowLaunch(const std::vector<std::string>& args) {
  for (const auto& arg : args) {
    if (arg.rfind("--window-role=", 0) == 0) {
      return true;
    }
  }
  return false;
}

// Focuses an already-running MediaNook top-level window (even if hidden in the
// system tray) and forwards any command-line file paths via WM_COPYDATA.
void ActivateExistingInstance(const std::vector<std::string>& args) {
  HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"MediaNook");
  if (existing == nullptr) {
    existing = ::FindWindowW(nullptr, L"MediaNook");
  }
  if (existing == nullptr) {
    return;
  }

  DWORD existing_pid = 0;
  ::GetWindowThreadProcessId(existing, &existing_pid);
  if (existing_pid != 0) {
    ::AllowSetForegroundWindow(existing_pid);
  }

  std::string payload;
  for (const auto& arg : args) {
    if (arg.empty()) continue;
    if (!payload.empty()) payload.push_back('\n');
    payload.append(arg);
  }
  if (!payload.empty()) {
    COPYDATASTRUCT cds{};
    cds.dwData = kCopyDataLaunchArgsMagic;
    cds.cbData = static_cast<DWORD>(payload.size());
    cds.lpData = payload.data();
    DWORD_PTR ignored = 0;
    ::SendMessageTimeoutW(existing, WM_COPYDATA, 0,
                          reinterpret_cast<LPARAM>(&cds), SMTO_ABORTIFHUNG,
                          3000, &ignored);
  }

  if (::IsIconic(existing)) {
    ::ShowWindow(existing, SW_RESTORE);
  } else {
    ::ShowWindow(existing, SW_SHOW);
  }
  ::SetForegroundWindow(existing);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  std::vector<std::string> command_line_arguments = GetCommandLineArguments();
  const bool is_detached_window =
      IsDetachedSubWindowLaunch(command_line_arguments);

  // Single-instance guard for the primary MediaNook shell; detached reader and
  // player sub-windows bypass the mutex so users can open multiple windows
  // side-by-side sharing the WAL SQLite database safely.
  HANDLE instance_mutex = nullptr;
  if (!is_detached_window) {
    instance_mutex = ::CreateMutexW(nullptr, TRUE, kSingleInstanceMutexName);
    if (instance_mutex != nullptr &&
        ::GetLastError() == ERROR_ALREADY_EXISTS) {
      ActivateExistingInstance(command_line_arguments);
      ::CloseHandle(instance_mutex);
      return EXIT_SUCCESS;
    }
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 820);
  const wchar_t* window_title =
      is_detached_window ? L"MediaNook Window" : L"MediaNook";
  if (!window.Create(window_title, origin, size)) {
    if (instance_mutex != nullptr) {
      ::ReleaseMutex(instance_mutex);
      ::CloseHandle(instance_mutex);
    }
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != nullptr) {
    ::ReleaseMutex(instance_mutex);
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
