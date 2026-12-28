#include "check_window.h"

#include <webkit2/webkit2.h>

static const char kBridge[] = "IdlixTurnstile";

static FlMethodChannel* channel = nullptr;
static GtkWindow* app_window = nullptr;
static GtkWidget* window = nullptr;

static void send(const char* method, const char* text) {
  g_autoptr(FlValue) args =
      text == nullptr ? fl_value_new_null() : fl_value_new_string(text);
  fl_method_channel_invoke_method(channel, method, args, nullptr, nullptr,
                                  nullptr);
}

static void close_window() {
  if (window != nullptr) gtk_widget_destroy(window);
}

static gboolean on_delete(GtkWidget* widget, GdkEvent* event, gpointer data) {
  send("closed", nullptr);
  return FALSE;  // Go on and destroy it.
}

static void on_message(WebKitUserContentManager* manager,
                       WebKitJavascriptResult* result, gpointer data) {
  g_autofree gchar* text =
      jsc_value_to_string(webkit_javascript_result_get_js_value(result));
  send("message", text);
}

static gboolean on_load_failed(WebKitWebView* view, WebKitLoadEvent event,
                               const gchar* uri, GError* error, gpointer data) {
  g_autofree gchar* text =
      g_strdup_printf("{\"error\":\"webview_error_%d\"}", error->code);
  send("message", text);
  return FALSE;
}

static const gchar* text_arg(FlValue* args, const char* name) {
  FlValue* value = fl_value_lookup_string(args, name);
  return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_STRING
             ? fl_value_get_string(value)
             : "";
}

static void open_window(FlValue* args) {
  close_window();

  g_autoptr(WebKitUserContentManager) manager =
      webkit_user_content_manager_new();
  g_signal_connect(manager, "script-message-received::IdlixTurnstile",
                   G_CALLBACK(on_message), nullptr);
  webkit_user_content_manager_register_script_message_handler(manager, kBridge);
  WebKitUserScript* script = webkit_user_script_new(
      "window.IdlixTurnstile = window.webkit.messageHandlers.IdlixTurnstile;",
      WEBKIT_USER_CONTENT_INJECT_TOP_FRAME,
      WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START, nullptr, nullptr);
  webkit_user_content_manager_add_script(manager, script);
  webkit_user_script_unref(script);

  GtkWidget* web = webkit_web_view_new_with_user_content_manager(manager);
  GdkRGBA dark;
  gdk_rgba_parse(&dark, "#1a1a1a");
  webkit_web_view_set_background_color(WEBKIT_WEB_VIEW(web), &dark);
  g_signal_connect(web, "load-failed", G_CALLBACK(on_load_failed), nullptr);

  SoupCookie* cookie = soup_cookie_new("did", text_arg(args, "deviceId"),
                                       text_arg(args, "host"), "/", -1);
  webkit_cookie_manager_add_cookie(
      webkit_web_context_get_cookie_manager(
          webkit_web_view_get_context(WEBKIT_WEB_VIEW(web))),
      cookie, nullptr, nullptr, nullptr);
  soup_cookie_free(cookie);

  window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  g_signal_connect(window, "destroy", G_CALLBACK(gtk_widget_destroyed),
                   &window);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_delete), nullptr);
  gtk_window_set_title(GTK_WINDOW(window), text_arg(args, "title"));
  gtk_window_set_transient_for(GTK_WINDOW(window), app_window);
  gtk_window_set_destroy_with_parent(GTK_WINDOW(window), TRUE);
  gtk_window_set_position(GTK_WINDOW(window), GTK_WIN_POS_CENTER_ON_PARENT);
  gtk_window_set_type_hint(GTK_WINDOW(window), GDK_WINDOW_TYPE_HINT_DIALOG);
  gtk_window_set_default_size(GTK_WINDOW(window), 380, 130);
  gtk_container_add(GTK_CONTAINER(window), web);
  gtk_widget_show_all(window);

  webkit_web_view_load_html(WEBKIT_WEB_VIEW(web), text_arg(args, "html"),
                            text_arg(args, "baseUrl"));
}

static void on_call(FlMethodChannel* self, FlMethodCall* call, gpointer data) {
  const gchar* method = fl_method_call_get_name(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (g_strcmp0(method, "open") == 0) {
    open_window(fl_method_call_get_args(call));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "close") == 0) {
    close_window();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

void check_window_register(FlView* view, GtkWindow* parent) {
  app_window = parent;
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "idlix/check_window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, on_call, nullptr, nullptr);
}
