namespace linux_onboarding {

    /**
     * Keyboard focus for our window on X11, where nobody else will provide it.
     *
     * The window is a Gtk.WindowType.POPUP, override-redirect, so the window
     * manager neither manages nor focuses it. That is wanted during practice: a
     * practised Alt+F4 or workspace switch has to land on the user's own windows
     * and not on ours. Outside practice it means no key ever arrives, so Escape
     * did nothing and the app, having no titlebar either, could not be closed.
     *
     * So focus is taken by hand while the user is reading, and handed back to
     * the window it came from for practice and at exit. Unlike the seat grab
     * this replaces (#29) it holds nothing: clicking another window moves focus
     * there as usual, and clicking this one brings it back.
     */
    public class X11Focus : GLib.Object {

        private static X11Focus? instance = null;

        private Gtk.Window window;
        private Gtk.GestureMultiPress click;
        private X.Window previous = X.None;
        private bool practising = false;

        /** Does nothing on a display that is not X11, where the compositor focuses us. */
        public static void attach (Gtk.Window window) {
            if (window.get_display () is Gdk.X11.Display) instance = new X11Focus (window);
        }

        /** The user is about to act on their own windows; stand aside. */
        public static void begin_practice () {
            if (instance == null) return;
            instance.practising = true;
            instance.give_back ();
        }

        public static void end_practice () {
            if (instance == null) return;
            instance.practising = false;
            // The practised shortcut may have been the one that locks the
            // screen, and focus taken now is the password prompt's.
            if (!session_locked ()) instance.take ();
        }

        private static bool session_locked () {
            try {
                var bus = Bus.get_sync (BusType.SYSTEM);
                var reply = bus.call_sync (
                    "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                    "org.freedesktop.DBus.Properties", "Get",
                    new Variant ("(ss)", "org.freedesktop.login1.Session", "LockedHint"),
                    new VariantType ("(v)"), DBusCallFlags.NONE, 500);
                return reply.get_child_value (0).get_variant ().get_boolean ();
            } catch (Error e) {
                return false;   // no logind, so nothing to ask
            }
        }

        private X11Focus (Gtk.Window window) {
            this.window = window;

            // An X window can only be focused once it is actually on screen.
            window.map_event.connect ((ev) => { take (); return false; });
            window.hide.connect (give_back);

            // Capture phase: buttons and web pages consume the click otherwise.
            click = new Gtk.GestureMultiPress (window);
            click.set_button (0);
            click.set_propagation_phase (Gtk.PropagationPhase.CAPTURE);
            click.pressed.connect ((n, x, y) => { take (); });
        }

        private void take () {
            var ours = window.get_window () as Gdk.X11.Window;
            if (practising || ours == null) return;

            unowned X.Display display = ((Gdk.X11.Display) window.get_display ()).get_xdisplay ();
            X.Window current;
            int revert_to;
            display.get_input_focus (out current, out revert_to);
            if (current == ours.get_xid ()) return;

            previous = current;
            set_focus (display, ours.get_xid ());
        }

        private void give_back () {
            if (previous == X.None) return;

            unowned X.Display display = ((Gdk.X11.Display) window.get_display ()).get_xdisplay ();
            // It may have been closed since. Focus left on us would send the
            // next synthesized shortcut to our own window, so follow the pointer.
            if (!set_focus (display, previous)) set_focus (display, (X.Window) X.POINTER_ROOT);
            previous = X.None;
        }

        // Trapped, because an untrapped X error ends the process, and windows
        // belonging to other programs can vanish at any moment.
        private bool set_focus (X.Display display, X.Window target) {
            Gdk.error_trap_push ();
            display.set_input_focus (target, X.RevertTo.PointerRoot, (int) X.CURRENT_TIME);
            return Gdk.error_trap_pop () == 0;
        }
    }
}
