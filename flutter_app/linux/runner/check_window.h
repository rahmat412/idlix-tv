#ifndef RUNNER_CHECK_WINDOW_H_
#define RUNNER_CHECK_WINDOW_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// Shows the site's security check in a small window of its own. The web view
// plugin would put it inside the app, but on Linux it does that by moving the
// whole Flutter view, which then stops drawing.
void check_window_register(FlView* view, GtkWindow* parent);

#endif  // RUNNER_CHECK_WINDOW_H_
