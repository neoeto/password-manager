#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr char kSecureClipboardChannel[] = "com.neopass/secure_clipboard";

bool OpenClipboardWithRetry(HWND hwnd) {
  for (int attempt = 0; attempt < 5; ++attempt) {
    if (::OpenClipboard(hwnd)) {
      return true;
    }
    ::Sleep(10);
  }
  return false;
}

std::wstring Utf8ToUtf16(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int required_length = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (required_length <= 0) {
    return std::wstring();
  }
  std::wstring wide(static_cast<size_t>(required_length), L'\0');
  const int converted = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), wide.data(),
      required_length);
  if (converted <= 0) {
    return std::wstring();
  }
  return wide;
}

bool SetClipboardUnicodeText(const std::wstring& text) {
  const size_t byte_size = (text.size() + 1) * sizeof(wchar_t);
  HGLOBAL memory = ::GlobalAlloc(GMEM_MOVEABLE, byte_size);
  if (memory == nullptr) {
    return false;
  }
  void* locked = ::GlobalLock(memory);
  if (locked == nullptr) {
    ::GlobalFree(memory);
    return false;
  }
  std::memcpy(locked, text.c_str(), byte_size);
  ::GlobalUnlock(memory);

  if (::SetClipboardData(CF_UNICODETEXT, memory) == nullptr) {
    ::GlobalFree(memory);
    return false;
  }
  return true;
}

bool SetClipboardDword(const wchar_t* format_name, DWORD value) {
  const UINT format = ::RegisterClipboardFormatW(format_name);
  if (format == 0) {
    return false;
  }
  HGLOBAL memory = ::GlobalAlloc(GMEM_MOVEABLE, sizeof(DWORD));
  if (memory == nullptr) {
    return false;
  }
  void* locked = ::GlobalLock(memory);
  if (locked == nullptr) {
    ::GlobalFree(memory);
    return false;
  }
  std::memcpy(locked, &value, sizeof(DWORD));
  ::GlobalUnlock(memory);

  if (::SetClipboardData(format, memory) == nullptr) {
    ::GlobalFree(memory);
    return false;
  }
  return true;
}

bool ParseSequenceNumber(const std::string& raw, DWORD* out_value) {
  if (raw.empty()) {
    return false;
  }
  errno = 0;
  char* end = nullptr;
  const unsigned long parsed = std::strtoul(raw.c_str(), &end, 10);
  if (errno != 0 || end == raw.c_str() || *end != '\0') {
    return false;
  }
  *out_value = static_cast<DWORD>(parsed);
  return true;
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
  RegisterSecureClipboardChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::RegisterSecureClipboardChannel() {
  secure_clipboard_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kSecureClipboardChannel,
          &flutter::StandardMethodCodec::GetInstance());

  secure_clipboard_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "write") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Error("INVALID_ARGUMENTS", "Missing arguments");
            return;
          }
          const auto text_it =
              args->find(flutter::EncodableValue("text"));
          const auto* text = text_it != args->end()
                                 ? std::get_if<std::string>(&text_it->second)
                                 : nullptr;
          if (text == nullptr) {
            result->Error("INVALID_ARGUMENTS", "Missing clipboard text");
            return;
          }
          const auto sensitive_it =
              args->find(flutter::EncodableValue("sensitive"));
          const bool sensitive =
              sensitive_it != args->end() &&
              std::holds_alternative<bool>(sensitive_it->second) &&
              std::get<bool>(sensitive_it->second);

          if (!OpenClipboardWithRetry(GetHandle())) {
            result->Error("CLIPBOARD_UNAVAILABLE", "Could not open clipboard");
            return;
          }

          bool wrote_text = false;
          bool marked_sensitive = false;
          if (::EmptyClipboard()) {
            const std::wstring wide = Utf8ToUtf16(*text);
            wrote_text = SetClipboardUnicodeText(wide);
            if (wrote_text && sensitive) {
              const bool excluded = SetClipboardDword(
                  L"ExcludeClipboardContentFromMonitorProcessing", 0);
              const bool no_history =
                  SetClipboardDword(L"CanIncludeInClipboardHistory", 0);
              const bool no_cloud =
                  SetClipboardDword(L"CanUploadToCloudClipboard", 0);
              marked_sensitive = excluded || no_history || no_cloud;
            }
          }
          ::CloseClipboard();

          if (!wrote_text) {
            result->Error("CLIPBOARD_ERROR", "Failed to write clipboard text");
            return;
          }

          const DWORD seq = ::GetClipboardSequenceNumber();
          flutter::EncodableMap response;
          response[flutter::EncodableValue("token")] =
              flutter::EncodableValue(std::to_string(seq));
          response[flutter::EncodableValue("markedSensitive")] =
              flutter::EncodableValue(marked_sensitive);
          response[flutter::EncodableValue("nativeAutoClear")] =
              flutter::EncodableValue(false);
          result->Success(flutter::EncodableValue(response));
          return;
        }

        if (call.method_name() == "clearIfMatches") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto token_it =
              args->find(flutter::EncodableValue("token"));
          const auto* token = token_it != args->end()
                                  ? std::get_if<std::string>(&token_it->second)
                                  : nullptr;
          DWORD expected_seq = 0;
          if (token == nullptr || !ParseSequenceNumber(*token, &expected_seq)) {
            result->Success(flutter::EncodableValue(false));
            return;
          }

          if (::GetClipboardSequenceNumber() != expected_seq) {
            result->Success(flutter::EncodableValue(false));
            return;
          }

          if (!OpenClipboardWithRetry(GetHandle())) {
            result->Success(flutter::EncodableValue(false));
            return;
          }

          bool cleared = false;
          if (::GetClipboardSequenceNumber() == expected_seq) {
            cleared = ::EmptyClipboard() != FALSE;
          }
          ::CloseClipboard();
          result->Success(flutter::EncodableValue(cleared));
          return;
        }

        result->NotImplemented();
      });
}

void FlutterWindow::OnDestroy() {
  if (secure_clipboard_channel_) {
    secure_clipboard_channel_->SetMethodCallHandler(nullptr);
    secure_clipboard_channel_.reset();
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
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
