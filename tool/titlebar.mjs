// Takes Windows' own title bar off the made window: Ark draws one (lib/title_bar.dart).
// Windows still does the dragging, snapping, double click and resizing, because the
// bar says it's a title bar. Run after `flutter create`; stops the build if the
// generated file isn't the one it knows.
import { readFileSync, writeFileSync } from 'node:fs';

const file = 'windows/runner/win32_window.cpp';
let s = readFileSync(file, 'utf8').replaceAll('\r\n', '\n');
const put = (at, text) => {
  if (s.split(at).length !== 2) throw new Error(`${file}: the generator changed, there's no single place for:\n${at}`);
  s = s.replace(at, () => text);
};

put('#include <flutter_windows.h>\n', `#include <commctrl.h>
#include <flutter_windows.h>
#include <windowsx.h>

#pragma comment(lib, "comctl32.lib")
`);

// The same numbers as in lib/title_bar.dart.
put('// The number of Win32Window objects that currently exist.', `constexpr const int kBarHeight = 38, kBarButtons = 3 * 46;

int EdgeOf(HWND window) {
  const UINT dpi = GetDpiForWindow(window);
  return GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
         GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
}

// What of Ark's own bar is under this point: the edge to resize by, the bar to
// drag, or nothing of Windows' business.
LRESULT BarAt(HWND window, LPARAM lparam) {
  POINT p = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
  RECT all;
  ScreenToClient(window, &p);
  GetClientRect(window, &all);
  const UINT dpi = GetDpiForWindow(window);
  if (p.y < 0 || p.y >= MulDiv(kBarHeight, dpi, 96)) return HTCLIENT;
  if (!IsZoomed(window) && p.y < MulDiv(5, dpi, 96)) return HTTOP;
  return p.x < all.right - MulDiv(kBarButtons, dpi, 96) ? HTCAPTION : HTCLIENT;
}

// Flutter's picture covers the whole window: over the bar it lets Windows through.
LRESULT CALLBACK ContentProc(HWND content, UINT message, WPARAM wparam, LPARAM lparam, UINT_PTR id, DWORD_PTR) {
  if (message == WM_NCHITTEST && BarAt(GetParent(content), lparam) != HTCLIENT) return HTTRANSPARENT;
  if (message == WM_NCDESTROY) RemoveWindowSubclass(content, ContentProc, id);
  return DefSubclassProc(content, message, wparam, lparam);
}

// The number of Win32Window objects that currently exist.`);

put('  switch (message) {\n    case WM_DESTROY:', `  switch (message) {
    case WM_NCCALCSIZE:
      if (wparam) {
        auto* sizes = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
        const LONG top = sizes->rgrc[0].top;
        const LRESULT result = DefWindowProc(hwnd, message, wparam, lparam);
        sizes->rgrc[0].top = top + (IsZoomed(hwnd) ? EdgeOf(hwnd) : 0);
        return result;
      }
      break;

    case WM_NCHITTEST: {
      const LRESULT result = DefWindowProc(hwnd, message, wparam, lparam);
      return result == HTCLIENT ? BarAt(hwnd, lparam) : result;
    }

    case WM_DESTROY:`);

put('  SetFocus(child_content_);\n}\n\nRECT', `  SetFocus(child_content_);
  SetWindowSubclass(content, ContentProc, 1, 0);
  SetWindowPos(window_handle_, nullptr, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

RECT`);

writeFileSync(file, s);

// Ctrl+Alt+A in every program: a quick note (lib/catching.dart). Windows tells only
// the window that asked for it, so Ark has the window ask (lib/window.dart, quick).
const own = 'windows/runner/flutter_window.cpp';
s = readFileSync(own, 'utf8').replaceAll('\r\n', '\n');
const add = (at, text) => {
  if (s.split(at).length !== 2) throw new Error(`${own}: the generator changed, there's no single place for:\n${at}`);
  s = s.replace(at, () => text);
};
add('#include <optional>\n', '#include <flutter/method_channel.h>\n#include <flutter/standard_method_codec.h>\n\n#include <optional>\n');
add('  switch (message) {\n    case WM_FONTCHANGE:', `  switch (message) {
    case WM_APP + 7:
      UnregisterHotKey(hwnd, 1);
      return wparam ? RegisterHotKey(hwnd, 1, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'A') != 0 : 1;

    case WM_HOTKEY:
      if (flutter_controller_ && wparam == 1) {
        flutter::MethodChannel<flutter::EncodableValue>(
            flutter_controller_->engine()->messenger(), "ark",
            &flutter::StandardMethodCodec::GetInstance())
            .InvokeMethod("quick", nullptr);
      }
      return 0;

    case WM_FONTCHANGE:`);
writeFileSync(own, s);
console.log('Ark draws the title bar');
