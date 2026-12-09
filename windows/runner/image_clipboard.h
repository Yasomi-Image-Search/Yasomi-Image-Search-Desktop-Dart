#ifndef YASOMI_IMAGE_CLIPBOARD_H_
#define YASOMI_IMAGE_CLIPBOARD_H_
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <memory>
std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
CreateImageClipboard(flutter::BinaryMessenger* messenger, HWND owner);
#endif
