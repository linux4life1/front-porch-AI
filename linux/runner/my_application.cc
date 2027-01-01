#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <gst/gst.h>

#include <cstring>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"
#include "spell_check_plugin.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char **dart_entrypoint_arguments;
  FlMethodChannel *launch_window_channel;
  FlMethodChannel *audio_support_channel;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication *self, FlView *view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Dart sends the saved theme's background before the window shows
// (lib/app/launch_window.dart), so the view never paints another colour
// before the first frame.
static void launch_window_method_cb(FlMethodChannel *channel,
                                    FlMethodCall *call, gpointer user_data) {
  FlView *view = FL_VIEW(user_data);
  FlValue *args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(fl_method_call_get_name(call), "setBackground") == 0 &&
      args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_INT) {
    const int64_t argb = fl_value_get_int(args);
    GdkRGBA color = {((argb >> 16) & 0xFF) / 255.0,
                     ((argb >> 8) & 0xFF) / 255.0, (argb & 0xFF) / 255.0,
                     1.0};
    fl_view_set_background_color(view, &color);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(call, response, &error)) {
    g_warning("launch_window: %s", error->message);
  }
}

// Dart asks before building any audio player (lib/services/audio_playback.dart):
// audioplayers throws an uncaught C++ exception, aborting the app, when
// GStreamer's playbin element is missing (no gst plugins-base installed).
static void audio_support_method_cb(FlMethodChannel *channel,
                                    FlMethodCall *call, gpointer user_data) {
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(fl_method_call_get_name(call), "canPlay") == 0) {
    gboolean can_play = FALSE;
    g_autoptr(GError) init_error = nullptr;
    if (gst_init_check(nullptr, nullptr, &init_error)) {
      GstElementFactory *playbin = gst_element_factory_find("playbin");
      can_play = playbin != nullptr;
      if (playbin != nullptr) gst_object_unref(playbin);
    } else {
      g_warning("audio_support: %s", init_error->message);
    }
    g_autoptr(FlValue) result = fl_value_new_bool(can_play);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(call, response, &error)) {
    g_warning("audio_support: %s", error->message);
  }
}

// Keep the header bar in sync with the window title. GTK can emit another
// notify::title when the header bar is updated, even for the same title;
// window_manager also updates the header bar. Avoid a notification loop.
static void sync_header_bar_title(GObject *window, GParamSpec *pspec,
                                  gpointer header_bar) {
  const gchar *title = gtk_window_get_title(GTK_WINDOW(window));
  GtkHeaderBar *bar = GTK_HEADER_BAR(header_bar);
  if (g_strcmp0(gtk_header_bar_get_title(bar), title) != 0) {
    gtk_header_bar_set_title(bar, title);
  }
}

// Implements GApplication::activate.
static void my_application_activate(GApplication *application) {
  MyApplication *self = MY_APPLICATION(application);
  GtkWindow *window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen *screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar *wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar *header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "Front Porch AI");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
    gtk_window_set_title(window, "Front Porch AI");
    g_signal_connect(window, "notify::title",
                     G_CALLBACK(sync_header_bar_title), header_bar);
  } else {
    gtk_window_set_title(window, "Front Porch AI");
  }

  gtk_window_set_default_size(window, 1280, 720);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);
  // Draw with Skia on every desktop: Impeller smears and ghosts text while a
  // local model is working the GPU (flutter/flutter#193927). Same switch as
  // macos/Runner/Info.plist and windows/runner/main.cpp.
  fl_dart_project_set_enable_impeller(project, FALSE);

  FlView *view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  // Registered by hand because generated_plugin_registrant.cc is a generated
  // file. The Windows runner registers its SpellCheckPlugin the same way.
  g_autoptr(FlPluginRegistrar) spell_check_registrar =
      fl_plugin_registry_get_registrar_for_plugin(FL_PLUGIN_REGISTRY(view),
                                                  "SpellCheckPlugin");
  spell_check_plugin_register_with_registrar(spell_check_registrar);

  g_autoptr(FlPluginRegistrar) launch_window_registrar =
      fl_plugin_registry_get_registrar_for_plugin(FL_PLUGIN_REGISTRY(view),
                                                  "LaunchWindow");
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->launch_window_channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(launch_window_registrar),
      "front_porch_ai/launch_window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->launch_window_channel, launch_window_method_cb, view, nullptr);

  self->audio_support_channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(launch_window_registrar),
      "front_porch_ai/audio_support", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->audio_support_channel, audio_support_method_cb, nullptr, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication *application,
                                                  gchar ***arguments,
                                                  int *exit_status) {
  MyApplication *self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication *application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication *application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject *object) {
  MyApplication *self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->launch_window_channel);
  g_clear_object(&self->audio_support_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass *klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication *self) {}

MyApplication *my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
