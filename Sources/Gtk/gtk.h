#include <adwaita.h>
#include <glib-unix.h>

/// Aus `gio/gdesktopappinfo.h`. Die Datei liegt in einem Ordner, den libadwaita nicht nennt.
GAppInfo *g_desktop_app_info_new_from_filename(const char *filename);
const char *g_desktop_app_info_get_filename(GAppInfo *info);

/// `gtk_accessible_update_property` nimmt beliebig viele Angaben, das kann Swift nicht rufen.
static inline void sage_bildschirmleser(GtkWidget *widget, GtkAccessibleProperty property, const char *text) {
    gtk_accessible_update_property(GTK_ACCESSIBLE(widget), property, text, -1);
}

/// Glibc zeigt diese beiden nur mit `_GNU_SOURCE`, und das setzt Swift nicht.
int faden_lies_kerne(int faden, unsigned long groesse, void *maske) __asm__("sched_getaffinity");
int faden_setze_kerne(int faden, unsigned long groesse, const void *maske) __asm__("sched_setaffinity");
