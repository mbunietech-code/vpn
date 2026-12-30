#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

#ifdef MVPN_VIP
#define APP_TITLE L"Mbunie VIP"
#define APP_MUTEX L"Local\\MbunieVipSingleInstance"
#else
#define APP_TITLE L"Mbunie VPN"
#define APP_MUTEX L"Local\\MbunieVpnSingleInstance"
#endif

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // One copy only: the app stays in the tray when its window is closed, so
  // opening it again shows that window instead of starting a second engine.
  // After an update the installer starts us while the old copy may still be
  // closing, so wait for it then.
  const bool after_update = wcsstr(command_line, L"--after-update") != nullptr;
  HANDLE instance_mutex =
      ::CreateMutexW(nullptr, FALSE, APP_MUTEX);
  const DWORD owned =
      ::WaitForSingleObject(instance_mutex, after_update ? 20000 : 0);
  if (owned != WAIT_OBJECT_0 && owned != WAIT_ABANDONED) {
    HWND existing =
        ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", APP_TITLE);
    if (existing != nullptr) {
      ::ShowWindow(existing, ::IsIconic(existing) ? SW_RESTORE : SW_SHOW);
      ::SetForegroundWindow(existing);
    }
    return EXIT_SUCCESS;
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

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  // A small, phone-like window; the menu runs down its right side.
  Win32Window::Size size(500, 620);
  if (!window.Create(APP_TITLE, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
