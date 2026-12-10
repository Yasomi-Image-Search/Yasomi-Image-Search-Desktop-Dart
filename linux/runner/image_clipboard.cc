#include "image_clipboard.h"
#include <gtk/gtk.h>
#include <cstring>

namespace {
struct ImageSelection {
  GdkPixbuf* image;
  gchar* text;
};
void provide_image(GtkClipboard*, GtkSelectionData* selection, guint info, gpointer data) {
  auto* content = static_cast<ImageSelection*>(data);
  if (info == 0) gtk_selection_data_set_pixbuf(selection, content->image);
  else gtk_selection_data_set_text(selection, content->text, -1);
}
void release_image(GtkClipboard*, gpointer data) {
  auto* content = static_cast<ImageSelection*>(data);
  if (content->image) g_object_unref(content->image);
  g_free(content->text);
  g_free(content);
}
int64_t dimension(FlValue* args, const char* key) {
  FlValue* value = args ? fl_value_lookup_string(args, key) : nullptr;
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_INT
      ? fl_value_get_int(value) : 0;
}
void handle_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  if (strcmp(fl_method_call_get_name(call), "writeImage") != 0) {
    g_autoptr(FlMethodResponse) response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
    fl_method_call_respond(call, response, nullptr);
    return;
  }
  FlValue* args = fl_method_call_get_args(call);
  if (!args || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) args = nullptr;
  const int64_t width = dimension(args, "width");
  const int64_t height = dimension(args, "height");
  FlValue* rgba = args ? fl_value_lookup_string(args, "rgba") : nullptr;
  FlValue* text = args ? fl_value_lookup_string(args, "text") : nullptr;
  const char* attribution = text && fl_value_get_type(text) == FL_VALUE_TYPE_STRING
      ? fl_value_get_string(text) : nullptr;
  if (width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
      width * height > 4 * 1024 * 1024 || !rgba ||
      fl_value_get_type(rgba) != FL_VALUE_TYPE_UINT8_LIST ||
      fl_value_get_length(rgba) != static_cast<size_t>(width * height * 4) ||
      !attribution || !*attribution || strlen(attribution) > 32768 ||
      !g_utf8_validate(attribution, -1, nullptr)) {
    g_autoptr(FlMethodResponse) response = FL_METHOD_RESPONSE(
        fl_method_error_response_new("invalid_image", "Clipboard image exceeds its limits", nullptr));
    fl_method_call_respond(call, response, nullptr);
    return;
  }
  g_autoptr(GBytes) bytes = g_bytes_new(fl_value_get_uint8_list(rgba), fl_value_get_length(rgba));
  GdkPixbuf* image = gdk_pixbuf_new_from_bytes(bytes, GDK_COLORSPACE_RGB, TRUE,
      8, static_cast<int>(width), static_cast<int>(height), static_cast<int>(width * 4));
  GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  auto* content = g_new0(ImageSelection, 1);
  content->image = image;
  content->text = g_strdup(attribution);
  GtkTargetList* targets = gtk_target_list_new(nullptr, 0);
  gtk_target_list_add_image_targets(targets, 0, TRUE);
  gtk_target_list_add_text_targets(targets, 1);
  gint count = 0;
  GtkTargetEntry* entries = gtk_target_table_new_from_list(targets, &count);
  const gboolean stored = image && clipboard && gtk_clipboard_set_with_data(
      clipboard, entries, count, provide_image, release_image, content);
  gtk_target_table_free(entries, count);
  gtk_target_list_unref(targets);
  if (!stored) release_image(nullptr, content);
  g_autoptr(FlMethodResponse) response = stored
      ? FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr))
      : FL_METHOD_RESPONSE(fl_method_error_response_new("clipboard_unavailable", "Could not copy image with attribution", nullptr));
  fl_method_call_respond(call, response, nullptr);
}
}
FlMethodChannel* create_image_clipboard(FlBinaryMessenger* messenger) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(messenger, "yasomi/image_clipboard", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, handle_call, nullptr, nullptr);
  return channel;
}
