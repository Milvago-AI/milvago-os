// milvagoos-dock: MilvagoOS's dock, at the bottom of the screen, above the
// windows (a layer surface, as the menu bar).
//   milvagoos-dock CSS NEW_WINDOW [--autohide]
// CSS: its stylesheet (milvagoos-theme renders it); NEW_WINDOW: the words of
// the entry its right-click menu shows, in the session's language.
// Its launchers are the ones chosen at install, one launcher file per line of
// /etc/milvagoos/dock. A dot under an app that has a window open; a click
// brings its windows to the front, minimized ones included, or starts the
// app when none is open; a right click offers a new window. A click makes the
// icon bounce: until the app's window opens when it starts it, once otherwise.
// No name over the icons.
// A minimized window waits right of the launchers, after a separator, under
// its app's icon; a click puts it back where it was. No picture of the
// window: the compositor draws none of a minimized one.
// The windows stop above it. With --autohide (Settings) it stays out of the
// way: a strip at the bottom of the screen brings it back under the pointer,
// and it slides away when the pointer leaves.
// Which windows are open, and which are minimized: the compositor tells, as
// they change (the wlr foreign-toplevel protocol, which Wayfire's
// foreign-toplevel plugin speaks; its description is fetched by build.sh).
// Built in the build container (dock/build.sh), never in the image.
#include <string.h>
#include <gtk/gtk.h>
#include <gio/gdesktopappinfo.h>
#include <gtk-layer-shell.h>
#include <gdk/gdkwayland.h>
#include "wlr-foreign-toplevel-management-unstable-v1-client-protocol.h"

typedef struct {
    GDesktopAppInfo *info;
    char *key;      // what its windows are called, in lower case
    gboolean open;  // one of its windows is there
    GtkWidget *image;
    GtkWidget *dot;
    GtkWidget *menu;
    guint bounce_timer;
} Launcher;

static GPtrArray *launchers;
static GtkWidget *window, *revealer;
static gboolean autohide, menu_open, hovered;
static guint hide_timer;

static void launch(Launcher *l, gboolean new_window) {
    if (new_window) {
        // The app's own "new window" entry where it has one (the browser).
        const gchar *const *actions = g_desktop_app_info_list_actions(l->info);
        for (; actions != NULL && *actions != NULL; actions++) {
            if (strcmp(*actions, "new-window") == 0) {
                g_desktop_app_info_launch_action(l->info, "new-window", NULL);
                return;
            }
        }
    }
    // Started apart from the dock (GLib's double fork): it outlives a restart
    // of the dock, which a change of look does.
    GError *error = NULL;
    if (!g_app_info_launch(G_APP_INFO(l->info), NULL, NULL, &error)) {
        g_printerr("milvagoos-dock: %s\n", error->message);
        g_error_free(error);
    }
}

// The bounce is the stylesheet's (dock.css, classes "bounce" and "launching"):
// added here, taken away when it is over or when the app's window is there.
static gboolean stop_bounce(gpointer data) {
    Launcher *l = data;
    if (l->bounce_timer != 0) {
        g_source_remove(l->bounce_timer);
        l->bounce_timer = 0;
    }
    GtkStyleContext *style = gtk_widget_get_style_context(l->image);
    gtk_style_context_remove_class(style, "bounce");
    gtk_style_context_remove_class(style, "launching");
    return G_SOURCE_REMOVE;
}

static gboolean bounce_over(gpointer data) {
    ((Launcher *)data)->bounce_timer = 0;
    return stop_bounce(data);
}

// until_open: an app starting bounces until its window shows, 8 seconds at
// most (one whose windows carry another name than its launcher's is never
// seen open); a click on an open one, a single bounce.
static void bounce(Launcher *l, gboolean until_open) {
    stop_bounce(l);
    gtk_style_context_add_class(gtk_widget_get_style_context(l->image), until_open ? "launching" : "bounce");
    l->bounce_timer = g_timeout_add(until_open ? 8000 : 700, bounce_over, l);
}

// The windows, as the compositor tells them: one Toplevel each, its new
// state applied at each "done".
typedef struct {
    struct zwlr_foreign_toplevel_handle_v1 *handle;
    char *app_id;
    gboolean minimized, minimized_next;
    GtkWidget *button;   // its entry right of the separator, while minimized
} Toplevel;

static GPtrArray *toplevels;
static GtkWidget *separator, *minimized_box;
static struct wl_display *display;
static struct wl_seat *seat;

static gboolean is_of(Toplevel *t, Launcher *l) {
    if (t->app_id == NULL) {
        return FALSE;
    }
    char *key = g_ascii_strdown(t->app_id, -1);
    gboolean same = strcmp(key, l->key) == 0;
    g_free(key);
    return same;
}

// Back on screen, in front.
static void show(Toplevel *t) {
    if (t->minimized) {
        zwlr_foreign_toplevel_handle_v1_unset_minimized(t->handle);
    }
    if (seat != NULL) {
        zwlr_foreign_toplevel_handle_v1_activate(t->handle, seat);
    }
    wl_display_flush(display);
}

static void show_app(Launcher *l) {
    for (guint i = 0; i < toplevels->len; i++) {
        Toplevel *t = g_ptr_array_index(toplevels, i);
        if (is_of(t, l)) {
            show(t);
        }
    }
}

static void on_minimized_clicked(GtkButton *button, Toplevel *t) {
    (void)button;
    show(t);
}

// A window's icon: its app's launcher in the dock, else the launcher
// installed under its name, else none (a plain one).
static GIcon *icon_of(Toplevel *t) {
    for (guint i = 0; i < launchers->len; i++) {
        Launcher *l = g_ptr_array_index(launchers, i);
        if (is_of(t, l)) {
            GIcon *icon = g_app_info_get_icon(G_APP_INFO(l->info));
            return icon != NULL ? g_object_ref(icon) : NULL;
        }
    }
    if (t->app_id == NULL) {
        return NULL;
    }
    char *name = g_strconcat(t->app_id, ".desktop", NULL);
    GDesktopAppInfo *info = g_desktop_app_info_new(name);
    g_free(name);
    if (info == NULL) {
        return NULL;
    }
    GIcon *icon = g_app_info_get_icon(G_APP_INFO(info));
    if (icon != NULL) {
        g_object_ref(icon);
    }
    g_object_unref(info);
    return icon;
}

// The dots, and the minimized windows' entries, after a change.
static void refresh(void) {
    for (guint i = 0; i < launchers->len; i++) {
        Launcher *l = g_ptr_array_index(launchers, i);
        l->open = FALSE;
        for (guint j = 0; j < toplevels->len && !l->open; j++) {
            l->open = is_of(g_ptr_array_index(toplevels, j), l);
        }
        GtkStyleContext *style = gtk_widget_get_style_context(l->dot);
        if (l->open) {
            gtk_style_context_add_class(style, "running");
            if (gtk_style_context_has_class(gtk_widget_get_style_context(l->image), "launching")) {
                stop_bounce(l);
            }
        } else {
            gtk_style_context_remove_class(style, "running");
        }
    }
    gboolean any = FALSE;
    for (guint i = 0; i < toplevels->len; i++) {
        Toplevel *t = g_ptr_array_index(toplevels, i);
        if (t->minimized && t->button == NULL) {
            GIcon *icon = icon_of(t);
            GtkWidget *image = icon != NULL ? gtk_image_new_from_gicon(icon, GTK_ICON_SIZE_DIALOG)
                                            : gtk_image_new_from_icon_name("application-x-executable", GTK_ICON_SIZE_DIALOG);
            g_clear_object(&icon);
            gtk_image_set_pixel_size(GTK_IMAGE(image), 52);
            GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
            gtk_container_add(GTK_CONTAINER(box), image);
            // Under it, the mark of a minimized window where a launcher has its dot.
            GtkWidget *mark = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
            gtk_widget_set_name(mark, "dot");
            gtk_style_context_add_class(gtk_widget_get_style_context(mark), "minimized");
            gtk_widget_set_halign(mark, GTK_ALIGN_CENTER);
            gtk_container_add(GTK_CONTAINER(box), mark);
            t->button = gtk_button_new();
            gtk_style_context_add_class(gtk_widget_get_style_context(t->button), "minimized");
            gtk_container_add(GTK_CONTAINER(t->button), box);
            g_signal_connect(t->button, "clicked", G_CALLBACK(on_minimized_clicked), t);
            gtk_container_add(GTK_CONTAINER(minimized_box), t->button);
            gtk_widget_show_all(t->button);
        } else if (!t->minimized && t->button != NULL) {
            gtk_widget_destroy(t->button);
            t->button = NULL;
        }
        any = any || t->button != NULL;
    }
    gtk_widget_set_visible(separator, any);
    gtk_widget_set_visible(minimized_box, any);
}

static void on_title(void *data, struct zwlr_foreign_toplevel_handle_v1 *h, const char *title) {
    (void)data; (void)h; (void)title;
}

static void on_app_id(void *data, struct zwlr_foreign_toplevel_handle_v1 *h, const char *app_id) {
    (void)h;
    Toplevel *t = data;
    g_free(t->app_id);
    t->app_id = g_strdup(app_id);
}

static void on_output(void *data, struct zwlr_foreign_toplevel_handle_v1 *h, struct wl_output *output) {
    (void)data; (void)h; (void)output;
}

static void on_state(void *data, struct zwlr_foreign_toplevel_handle_v1 *h, struct wl_array *state) {
    (void)h;
    Toplevel *t = data;
    t->minimized_next = FALSE;
    uint32_t *s;
    wl_array_for_each(s, state) {
        if (*s == ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_MINIMIZED) {
            t->minimized_next = TRUE;
        }
    }
}

static void on_done(void *data, struct zwlr_foreign_toplevel_handle_v1 *h) {
    (void)h;
    Toplevel *t = data;
    t->minimized = t->minimized_next;
    refresh();
}

static void on_closed(void *data, struct zwlr_foreign_toplevel_handle_v1 *h) {
    Toplevel *t = data;
    if (t->button != NULL) {
        gtk_widget_destroy(t->button);
    }
    g_ptr_array_remove(toplevels, t);
    zwlr_foreign_toplevel_handle_v1_destroy(h);
    g_free(t->app_id);
    g_free(t);
    refresh();
}

static void on_parent(void *data, struct zwlr_foreign_toplevel_handle_v1 *h, struct zwlr_foreign_toplevel_handle_v1 *parent) {
    (void)data; (void)h; (void)parent;
}

static const struct zwlr_foreign_toplevel_handle_v1_listener toplevel_listener = {
    .title = on_title,
    .app_id = on_app_id,
    .output_enter = on_output,
    .output_leave = on_output,
    .state = on_state,
    .done = on_done,
    .closed = on_closed,
    .parent = on_parent,
};

static void on_toplevel(void *data, struct zwlr_foreign_toplevel_manager_v1 *m, struct zwlr_foreign_toplevel_handle_v1 *h) {
    (void)data; (void)m;
    Toplevel *t = g_new0(Toplevel, 1);
    t->handle = h;
    g_ptr_array_add(toplevels, t);
    zwlr_foreign_toplevel_handle_v1_add_listener(h, &toplevel_listener, t);
}

static void on_finished(void *data, struct zwlr_foreign_toplevel_manager_v1 *m) {
    (void)data;
    zwlr_foreign_toplevel_manager_v1_destroy(m);
}

static const struct zwlr_foreign_toplevel_manager_v1_listener manager_listener = {
    .toplevel = on_toplevel,
    .finished = on_finished,
};

static void on_global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
    (void)data;
    if (strcmp(interface, zwlr_foreign_toplevel_manager_v1_interface.name) == 0) {
        struct zwlr_foreign_toplevel_manager_v1 *m =
            wl_registry_bind(registry, name, &zwlr_foreign_toplevel_manager_v1_interface, MIN(version, 3));
        zwlr_foreign_toplevel_manager_v1_add_listener(m, &manager_listener, NULL);
    }
}

static void on_global_remove(void *data, struct wl_registry *registry, uint32_t name) {
    (void)data; (void)registry; (void)name;
}

static const struct wl_registry_listener registry_listener = {
    .global = on_global,
    .global_remove = on_global_remove,
};

// hovered: the pointer is over the dock, as its comings and goings say. A
// leave can also come while the dock grows under a pointer that stays: the
// pointer's next move puts that right before the dock slides away.
static gboolean hide_now(gpointer data) {
    (void)data;
    hide_timer = 0;
    if (!menu_open && !hovered) {
        gtk_revealer_set_reveal_child(GTK_REVEALER(revealer), FALSE);
    }
    return G_SOURCE_REMOVE;
}

static void hide_soon(void) {
    if (autohide && hide_timer == 0) {
        hide_timer = g_timeout_add(600, hide_now, NULL);
    }
}

static gboolean on_enter(GtkWidget *w, GdkEvent *e, gpointer data) {
    (void)w; (void)e; (void)data;
    hovered = TRUE;
    if (hide_timer != 0) {
        g_source_remove(hide_timer);
        hide_timer = 0;
    }
    gtk_revealer_set_reveal_child(GTK_REVEALER(revealer), TRUE);
    return FALSE;
}

static gboolean on_leave(GtkWidget *w, GdkEventCrossing *e, gpointer data) {
    (void)w; (void)data;
    if (e->detail != GDK_NOTIFY_INFERIOR) {
        hovered = FALSE;
        hide_soon();
    }
    return FALSE;
}

// The menu took the pointer: once it is gone, the dock slides away unless the
// pointer is still over it.
static void on_menu_done(GtkMenuShell *menu, gpointer data) {
    (void)menu; (void)data;
    menu_open = FALSE;
    hide_soon();   // hide_now keeps it if the pointer is back over it
}

static void on_new_window(GtkMenuItem *item, Launcher *l) {
    (void)item;
    bounce(l, FALSE);
    launch(l, TRUE);
}

static void on_clicked(GtkButton *button, Launcher *l) {
    (void)button;
    if (l->open) {
        bounce(l, FALSE);
        show_app(l);
    } else {
        bounce(l, TRUE);
        launch(l, FALSE);
    }
}

static gboolean on_press(GtkWidget *button, GdkEventButton *e, Launcher *l) {
    if (e->type != GDK_BUTTON_PRESS || e->button != GDK_BUTTON_SECONDARY) {
        return FALSE;
    }
    menu_open = TRUE;
    gtk_menu_popup_at_widget(GTK_MENU(l->menu), button, GDK_GRAVITY_NORTH, GDK_GRAVITY_SOUTH, (GdkEvent*)e);
    return TRUE;
}

static GtkWidget *launcher_button(const char *path, const char *new_window) {
    GDesktopAppInfo *info = g_desktop_app_info_new_from_filename(path);
    if (info == NULL) {
        g_printerr("milvagoos-dock: no launcher %s\n", path);
        return NULL;
    }
    Launcher *l = g_new0(Launcher, 1);
    l->info = info;
    // Its windows carry the name its launcher announces, else the launcher's
    // own name (google-chrome.desktop: google-chrome).
    const char *wm_class = g_desktop_app_info_get_startup_wm_class(info);
    char *base = g_path_get_basename(path);
    if (g_str_has_suffix(base, ".desktop")) {
        base[strlen(base) - strlen(".desktop")] = '\0';
    }
    l->key = g_ascii_strdown(wm_class != NULL ? wm_class : base, -1);
    g_free(base);
    g_ptr_array_add(launchers, l);

    GtkWidget *button = gtk_button_new();
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    GIcon *icon = g_app_info_get_icon(G_APP_INFO(info));
    GtkWidget *image = icon != NULL ? gtk_image_new_from_gicon(icon, GTK_ICON_SIZE_DIALOG)
                                    : gtk_image_new_from_icon_name("application-x-executable", GTK_ICON_SIZE_DIALOG);
    gtk_image_set_pixel_size(GTK_IMAGE(image), 52);
    l->image = image;
    gtk_container_add(GTK_CONTAINER(box), image);
    l->dot = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_name(l->dot, "dot");
    gtk_widget_set_halign(l->dot, GTK_ALIGN_CENTER);
    gtk_container_add(GTK_CONTAINER(box), l->dot);
    gtk_container_add(GTK_CONTAINER(button), box);
    g_signal_connect(button, "clicked", G_CALLBACK(on_clicked), l);
    g_signal_connect(button, "button-press-event", G_CALLBACK(on_press), l);

    l->menu = gtk_menu_new();
    GtkWidget *item = gtk_menu_item_new_with_label(new_window);
    g_signal_connect(item, "activate", G_CALLBACK(on_new_window), l);
    gtk_menu_shell_append(GTK_MENU_SHELL(l->menu), item);
    gtk_widget_show_all(l->menu);
    gtk_menu_attach_to_widget(GTK_MENU(l->menu), button, NULL);
    g_signal_connect(l->menu, "deactivate", G_CALLBACK(on_menu_done), NULL);
    return button;
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);
    if (argc < 3) {
        g_printerr("usage: milvagoos-dock CSS NEW_WINDOW [--autohide]\n");
        return 2;
    }
    autohide = argc > 3 && strcmp(argv[3], "--autohide") == 0;
    launchers = g_ptr_array_new();

    GtkCssProvider *css = gtk_css_provider_new();
    gtk_css_provider_load_from_path(css, argv[1], NULL);
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), GTK_STYLE_PROVIDER(css),
        GTK_STYLE_PROVIDER_PRIORITY_USER);

    window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_layer_init_for_window(GTK_WINDOW(window));
    gtk_layer_set_namespace(GTK_WINDOW(window), "milvagoos-dock");
    gtk_layer_set_layer(GTK_WINDOW(window), GTK_LAYER_SHELL_LAYER_TOP);
    gtk_layer_set_anchor(GTK_WINDOW(window), GTK_LAYER_SHELL_EDGE_BOTTOM, TRUE);
    if (!autohide) {
        // The windows stop above it: its whole height, margins included.
        gtk_layer_auto_exclusive_zone_enable(GTK_WINDOW(window));
    }

    GtkWidget *column = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    revealer = gtk_revealer_new();
    gtk_revealer_set_transition_type(GTK_REVEALER(revealer), GTK_REVEALER_TRANSITION_TYPE_SLIDE_UP);
    gtk_revealer_set_transition_duration(GTK_REVEALER(revealer), autohide ? 220 : 0);
    GtkWidget *capsule = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
    toplevels = g_ptr_array_new();
    gtk_widget_set_name(capsule, "capsule");
    gtk_container_add(GTK_CONTAINER(revealer), capsule);
    gtk_container_add(GTK_CONTAINER(column), revealer);
    // What brings a hidden dock back: a strip the pointer reaches at the
    // bottom of the screen. Below the capsule, its margin otherwise.
    GtkWidget *edge = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_name(edge, "edge");
    gtk_container_add(GTK_CONTAINER(column), edge);
    gtk_container_add(GTK_CONTAINER(window), column);

    char *list = NULL;
    if (!g_file_get_contents("/etc/milvagoos/dock", &list, NULL, NULL)) {
        g_printerr("milvagoos-dock: no /etc/milvagoos/dock\n");
        return 1;
    }
    char **paths = g_strsplit(list, "\n", -1);
    for (char **path = paths; *path != NULL; path++) {
        if (**path == '\0') {
            continue;
        }
        GtkWidget *button = launcher_button(*path, argv[2]);
        if (button != NULL) {
            gtk_container_add(GTK_CONTAINER(capsule), button);
        }
    }
    g_strfreev(paths);
    g_free(list);
    separator = gtk_separator_new(GTK_ORIENTATION_VERTICAL);
    gtk_container_add(GTK_CONTAINER(capsule), separator);
    minimized_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
    gtk_container_add(GTK_CONTAINER(capsule), minimized_box);

    gtk_widget_add_events(window, GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK | GDK_POINTER_MOTION_MASK);
    g_signal_connect(window, "enter-notify-event", G_CALLBACK(on_enter), NULL);
    g_signal_connect(window, "motion-notify-event", G_CALLBACK(on_enter), NULL);
    g_signal_connect(window, "leave-notify-event", G_CALLBACK(on_leave), NULL);
    g_signal_connect(window, "destroy", G_CALLBACK(gtk_main_quit), NULL);
    gtk_revealer_set_reveal_child(GTK_REVEALER(revealer), !autohide);
    gtk_widget_show_all(window);
    gtk_widget_hide(separator);
    gtk_widget_hide(minimized_box);

    GdkDisplay *gdk = gdk_display_get_default();
    if (GDK_IS_WAYLAND_DISPLAY(gdk)) {
        display = gdk_wayland_display_get_wl_display(gdk);
        seat = gdk_wayland_seat_get_wl_seat(gdk_display_get_default_seat(gdk));
        wl_registry_add_listener(wl_display_get_registry(display), &registry_listener, NULL);
    }
    gtk_main();
    return 0;
}
