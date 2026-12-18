// milvagoos-dock: MilvagoOS's dock, at the bottom of the screen, above the
// windows (a layer surface, as the menu bar).
//   milvagoos-dock CSS NEW_WINDOW [--autohide]
// CSS: its stylesheet (milvagoos-theme renders it); NEW_WINDOW: the words of
// the entry its right-click menu shows, in the session's language.
// Its launchers are the ones chosen at install, one launcher file per line of
// /etc/milvagoos/dock. A dot under an app that has a window open; a click
// brings that window to the front (back from the taskbar too), or starts the
// app when none is open; a right click offers a new window. A click makes the
// icon bounce: until the app's window opens when it starts it, once otherwise.
// No name over the icons.
// The windows stop above it. With --autohide (Settings) it stays out of the
// way: a strip at the bottom of the screen brings it back under the pointer,
// and it slides away when the pointer leaves.
// Which windows are open: the compositor's list of them (wlrctl, which reads
// it as the menu bar's taskbar does), asked every second.
// ponytail: one wlrctl per second; the foreign-toplevel protocol spoken here
// is the upgrade if that ever shows in the processor's load.
// Built in the build container (dock/build.sh), never in the image.
#include <string.h>
#include <gtk/gtk.h>
#include <gio/gdesktopappinfo.h>
#include <gtk-layer-shell.h>

typedef struct {
    GDesktopAppInfo *info;
    char *key;      // what its windows are called, in lower case
    char *app_id;   // what an open one is called right now, NULL if none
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

static void focus(const char *app_id) {
    char *match = g_strdup_printf("app_id:%s", app_id);
    char *argv[] = {"wlrctl", "toplevel", "focus", match, NULL};
    g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH | G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL,
        NULL, NULL, NULL, NULL);
    g_free(match);
}

// The open windows, one "APP_ID: TITLE" line each: the dots follow.
static gboolean poll_windows(gpointer data) {
    (void)data;
    char *argv[] = {"wlrctl", "toplevel", "list", NULL};
    char *out = NULL;
    if (!g_spawn_sync(NULL, argv, NULL, G_SPAWN_SEARCH_PATH | G_SPAWN_STDERR_TO_DEV_NULL,
            NULL, NULL, &out, NULL, NULL, NULL)) {
        return G_SOURCE_CONTINUE;
    }
    for (guint i = 0; i < launchers->len; i++) {
        Launcher *l = g_ptr_array_index(launchers, i);
        g_clear_pointer(&l->app_id, g_free);
    }
    char **lines = g_strsplit(out, "\n", -1);
    for (char **line = lines; *line != NULL; line++) {
        const char *sep = strstr(*line, ": ");
        char *id = sep != NULL ? g_strndup(*line, sep - *line) : g_strdup(*line);
        char *key = g_ascii_strdown(id, -1);
        for (guint i = 0; i < launchers->len; i++) {
            Launcher *l = g_ptr_array_index(launchers, i);
            if (l->app_id == NULL && *key != '\0' && strcmp(key, l->key) == 0) {
                l->app_id = g_strdup(id);
            }
        }
        g_free(key);
        g_free(id);
    }
    g_strfreev(lines);
    g_free(out);
    for (guint i = 0; i < launchers->len; i++) {
        Launcher *l = g_ptr_array_index(launchers, i);
        GtkStyleContext *style = gtk_widget_get_style_context(l->dot);
        if (l->app_id != NULL) {
            gtk_style_context_add_class(style, "running");
            if (gtk_style_context_has_class(gtk_widget_get_style_context(l->image), "launching")) {
                stop_bounce(l);
            }
        } else {
            gtk_style_context_remove_class(style, "running");
        }
    }
    return G_SOURCE_CONTINUE;
}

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
    if (l->app_id != NULL) {
        bounce(l, FALSE);
        focus(l->app_id);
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

    gtk_widget_add_events(window, GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK | GDK_POINTER_MOTION_MASK);
    g_signal_connect(window, "enter-notify-event", G_CALLBACK(on_enter), NULL);
    g_signal_connect(window, "motion-notify-event", G_CALLBACK(on_enter), NULL);
    g_signal_connect(window, "leave-notify-event", G_CALLBACK(on_leave), NULL);
    g_signal_connect(window, "destroy", G_CALLBACK(gtk_main_quit), NULL);
    gtk_revealer_set_reveal_child(GTK_REVEALER(revealer), !autohide);
    gtk_widget_show_all(window);

    poll_windows(NULL);
    g_timeout_add_seconds(1, poll_windows, NULL);
    gtk_main();
    return 0;
}
