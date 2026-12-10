#include "image_clipboard.h"
#include <flutter/standard_method_codec.h>
#include <cstring>
#include <vector>

namespace {
using Value = flutter::EncodableValue;
const Value* Field(const flutter::EncodableMap& map, const char* name) {
  const auto found = map.find(Value(name));
  return found == map.end() ? nullptr : &found->second;
}
int Dimension(const Value* value) {
  if (!value) return 0;
  if (const auto* number = std::get_if<int32_t>(value)) return *number;
  if (const auto* number = std::get_if<int64_t>(value)) {
    if (*number > 0 && *number <= 4096) return static_cast<int>(*number);
  }
  return 0;
}
}

std::unique_ptr<flutter::MethodChannel<Value>> CreateImageClipboard(
    flutter::BinaryMessenger* messenger, HWND owner) {
  auto channel = std::make_unique<flutter::MethodChannel<Value>>(
      messenger, "yasomi/image_clipboard", &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler([owner](const auto& call, auto result) {
    if (call.method_name() != "writeImage") {
      result->NotImplemented();
      return;
    }
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    const int width = args ? Dimension(Field(*args, "width")) : 0;
    const int height = args ? Dimension(Field(*args, "height")) : 0;
    const auto* rgba_value = args ? Field(*args, "rgba") : nullptr;
    const auto* rgba = rgba_value ? std::get_if<std::vector<uint8_t>>(rgba_value) : nullptr;
    const auto* text_value = args ? Field(*args, "text") : nullptr;
    const auto* text = text_value ? std::get_if<std::string>(text_value) : nullptr;
    if (width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        static_cast<int64_t>(width) * height > 4 * 1024 * 1024 || !rgba ||
        rgba->size() != static_cast<size_t>(width) * height * 4 ||
        !text || text->empty() || text->size() > 32768) {
      result->Error("invalid_image", "Clipboard image exceeds its limits");
      return;
    }
    const int text_length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
        text->data(), static_cast<int>(text->size()), nullptr, 0);
    if (text_length <= 0 || text->find('\0') != std::string::npos) {
      result->Error("invalid_image", "Invalid image attribution");
      return;
    }
    HGLOBAL bitmap = GlobalAlloc(GMEM_MOVEABLE, sizeof(BITMAPV5HEADER) + rgba->size());
    HGLOBAL attribution = GlobalAlloc(GMEM_MOVEABLE,
        (static_cast<size_t>(text_length) + 1) * sizeof(wchar_t));
    auto* dib = bitmap ? static_cast<BITMAPV5HEADER*>(GlobalLock(bitmap)) : nullptr;
    auto* wide = attribution ? static_cast<wchar_t*>(GlobalLock(attribution)) : nullptr;
    if (!dib || !wide) {
      if (dib) GlobalUnlock(bitmap);
      if (wide) GlobalUnlock(attribution);
      if (bitmap) GlobalFree(bitmap);
      if (attribution) GlobalFree(attribution);
      result->Error("clipboard_unavailable", "Clipboard memory unavailable");
      return;
    }
    std::memset(dib, 0, sizeof(*dib));
    dib->bV5Size = sizeof(*dib);
    dib->bV5Width = width;
    dib->bV5Height = -height;
    dib->bV5Planes = 1;
    dib->bV5BitCount = 32;
    dib->bV5Compression = BI_BITFIELDS;
    dib->bV5SizeImage = static_cast<DWORD>(rgba->size());
    dib->bV5RedMask = 0x000000ff;
    dib->bV5GreenMask = 0x0000ff00;
    dib->bV5BlueMask = 0x00ff0000;
    dib->bV5AlphaMask = 0xff000000;
    dib->bV5CSType = LCS_sRGB;
    auto* pixels = reinterpret_cast<uint8_t*>(dib + 1);
    std::memcpy(pixels, rgba->data(), rgba->size());
    MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text->data(),
        static_cast<int>(text->size()), wide, text_length);
    wide[text_length] = L'\0';
    GlobalUnlock(bitmap);
    GlobalUnlock(attribution);
    bool image_set = false;
    bool text_set = false;
    if (OpenClipboard(owner)) {
      if (EmptyClipboard()) {
        image_set = SetClipboardData(CF_DIBV5, bitmap) != nullptr;
        text_set = SetClipboardData(CF_UNICODETEXT, attribution) != nullptr;
      }
      CloseClipboard();
    }
    // SetClipboardData transfers ownership only on success.
    if (!image_set) GlobalFree(bitmap);
    if (!text_set) GlobalFree(attribution);
    if (image_set && text_set) result->Success();
    else result->Error("clipboard_unavailable", "Could not copy image with attribution");
  });
  return channel;
}
