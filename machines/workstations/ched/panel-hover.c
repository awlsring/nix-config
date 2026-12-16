// Waybar CFFI module. Attach to real widgets so hidden icons and scaling
// never require guessing the position of a button.
#include "waybar_cffi_module.h"
#include <sys/socket.h>
#include <unistd.h>

const size_t wbcffi_version = 2;
typedef struct {
    const char *pending, *current;
    guint timer;
    int channel;
} Panels;

// Let SwayNC render its own history and actions. Its hover timer starts
// when the pointer leaves the bell, just like the local panel timer.
static void notifications(const char *action) {
    GDBusConnection *bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (!bus) return;
    g_dbus_connection_call(bus, "org.erikreider.swaync.cc", "/org/erikreider/swaync/cc",
                           "org.erikreider.swaync.cc", "PanelHover", g_variant_new("(s)", action),
                           NULL, G_DBUS_CALL_FLAGS_NONE, 1000, NULL, NULL, NULL);
    g_object_unref(bus);
}

static void stop(Panels *p) {
    if (g_strcmp0(p->current, "notifications") == 0) notifications("close");
    if (p->channel >= 0) close(p->channel);
    p->channel = -1;
    p->current = NULL;
}

static gboolean show_panel(gpointer data) {
    Panels *p = data;
    p->timer = 0;
    if (g_str_equal(p->pending, "notifications")) {
        if (p->current != p->pending) stop(p);
        p->current = p->pending;
        notifications("enter");
        return G_SOURCE_REMOVE;
    }
    if (p->current == p->pending &&
        send(p->channel, "+", 1, MSG_NOSIGNAL | MSG_DONTWAIT) == 1)
        return G_SOURCE_REMOVE;
    stop(p);

    // EOF dismisses the previous popup on switch, reload or logout.
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, pair)) return G_SOURCE_REMOVE;
    GSubprocessLauncher *launcher = g_subprocess_launcher_new(G_SUBPROCESS_FLAGS_NONE);
    g_subprocess_launcher_take_stdin_fd(launcher, pair[1]);
    GError *error = NULL;
    GSubprocess *child = g_subprocess_launcher_spawn(
        launcher, &error, PANEL, p->pending, "--hover", NULL);
    g_object_unref(launcher);
    if (child) {
        p->channel = pair[0];
        p->current = p->pending;
        g_object_unref(child);
    } else {
        close(pair[0]);
        g_warning("Cannot open panel: %s", error->message);
        g_error_free(error);
    }
    return G_SOURCE_REMOVE;
}

static gboolean event(GtkWidget *widget, GdkEvent *e, gpointer root) {
    Panels *p = g_object_get_data(root, "panels");
    if (!p) return FALSE;
    const char *mode = g_object_get_data(G_OBJECT(widget), "panel-mode");
    if (e->type == GDK_BUTTON_PRESS) {
        g_clear_handle_id(&p->timer, g_source_remove);
        if (e->button.button != 1) {
            stop(p);
            return FALSE; // Keep middle and right click actions.
        }
        p->pending = mode;
        show_panel(p);
        return TRUE;
    }
    if (e->type != GDK_ENTER_NOTIFY && e->type != GDK_LEAVE_NOTIFY) return FALSE;
    if (e->crossing.detail == GDK_NOTIFY_INFERIOR) return FALSE;
    g_clear_handle_id(&p->timer, g_source_remove);
    if (e->type == GDK_ENTER_NOTIFY) {
        p->pending = mode;
        p->timer = g_timeout_add(140, show_panel, p);
    } else if (p->current == mode) {
        if (g_str_equal(mode, "notifications"))
            notifications("leave");
        else
            send(p->channel, "-", 1, MSG_NOSIGNAL | MSG_DONTWAIT);
    }
    return FALSE;
}

static void attach(GtkWidget *widget, gpointer root) {
    static const char *names[] = {"custom-tailscale", "custom-notifications", "pulseaudio",
                                  "custom-airpods", "bluetooth", "network", "battery",
                                  "custom-stats", "clock", "custom-weather", "custom-playing", "custom-control"};
    static const char *modes[] = {"tailscale", "notifications", "volume",
                                  "airpods", "bluetooth", "wifi", "battery",
                                  "monitor", "calendar", "weather", "playing", "control"};
    G_STATIC_ASSERT(G_N_ELEMENTS(names) == G_N_ELEMENTS(modes));
    if (GTK_IS_LABEL(widget)) {
        GtkWidget *box = gtk_widget_get_parent(widget);
        if (!GTK_IS_EVENT_BOX(box)) return;
        for (size_t i = 0; i < G_N_ELEMENTS(names); ++i) {
            if (g_strcmp0(gtk_widget_get_name(widget), names[i])) continue;
            g_object_set_data(G_OBJECT(box), "panel-mode", (gpointer)modes[i]);
            g_signal_connect_object(box, "event", G_CALLBACK(event), root, 0);
        }
    } else if (GTK_IS_CONTAINER(widget)) {
        gtk_container_foreach(GTK_CONTAINER(widget), attach, root);
    }
}

static void mapped(GtkWidget *root, gpointer data) {
    g_signal_handlers_disconnect_by_func(root, mapped, data);
    attach(gtk_widget_get_toplevel(root), root);
}

void *wbcffi_init(const wbcffi_init_info *info, const wbcffi_config_entry *config, size_t len) {
    GtkContainer *root = info->get_root_widget(info->obj);
    Panels *p = g_new0(Panels, 1);
    p->channel = -1;
    g_object_set_data(G_OBJECT(root), "panels", p);
    g_signal_connect(root, "map", G_CALLBACK(mapped), p);
    return g_object_ref(root);
}

void wbcffi_deinit(void *instance) {
    Panels *p = g_object_steal_data(instance, "panels");
    g_clear_handle_id(&p->timer, g_source_remove);
    stop(p);
    g_free(p);
    g_object_unref(instance);
}
