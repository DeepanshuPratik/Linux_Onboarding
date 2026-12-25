/****************************************************************************************
 * Copyright (c) 2023 Deepanshu Pratik <deepanshu.pratik@gmail.com>                     *
 *                                                                                      *
 * This program is free software; you can redistribute it and/or modify it under        *
 * the terms of the Apache License as published by the Free Software                    *
 * Foundation; either version 2 of the License, or (at your option) any later           *
 * version.                                                                             *
 *                                                                                      *
 * This program is distributed in the hope that it will be useful, but WITHOUT ANY      *
 * WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A      *
 * PARTICULAR PURPOSE. See the Apache License for more details.                         *
 *                                                                                      *
 * You should have received a copy of the Apache License along with this program.       *
 *  If not, see <http://www.apache.org/licenses/>.                                      *
 ****************************************************************************************/

namespace linux_onboarding {

    /**
     * Finds which branding is active, if any.
     *
     * Branding used to be compiled in; now it is a distro's own package,
     * installed under Constants.BRANDING_ROOT_BASE and named by a one-line
     * pointer at Constants.BRANDING_POINTER_FILE. This is the seam every other
     * branding-aware class (Branding, SlideScheme, WorkflowLocator) reads
     * through rather than touching those two constants directly.
     *
     * Three ways for a normal build to end up with an active branding, tried in order:
     *
     *   1. $LINUX_ONBOARDING_BRANDING_DIR — a runtime dev/test override, no
     *      rebuild needed: point it straight at an example/branding/<name>/.
     *   2. Constants.BRANDING_POINTER_FILE — the real packaging contract. A
     *      distro's branding package drops this file naming a directory it
     *      also installed under Constants.BRANDING_ROOT_BASE, and depends on
     *      this package to read it.
     *   3. Constants.BUILD_BRANDING_DIR — baked in only when -DBranding_dir
     *      was passed at configure time. A convenience for running straight
     *      against one example/branding/<name>/ while developing, with
     *      neither an env var nor a /etc file.
     *
     * A -Ddev=true build puts one more between 1 and 2: the example that suits
     * the running desktop. Ahead of the pointer file, because a developer's
     * machine may well have a real branding installed.
     *
     * None of these present is not an error: Branding and WorkflowLocator
     * both already degrade to "nothing configured" gracefully — the same
     * shrug a distro forgetting a logo.png gets today.
     */
    public class BrandingLocator : GLib.Object {

        private static BrandingLocator? instance = null;

        /** Absolute path to the active branding's directory, or null. */
        public string? root_dir { get; private set; default = null; }

        /** The active branding's name, or null when nothing is configured. */
        public string? name { get; private set; default = null; }

        public static BrandingLocator get_default () {
            if (instance == null) {
                var chosen = Environment.get_variable ("LINUX_ONBOARDING_BRANDING_DIR");
                if ((chosen == null || chosen.strip () == "") && DEV_EXAMPLES_DIR != "")
                    chosen = example_for (DEV_EXAMPLES_DIR, Desktop.get_default ().candidates);
                instance = resolve (chosen,
                                     BRANDING_POINTER_FILE, BRANDING_ROOT_BASE, BUILD_BRANDING_DIR);
            }
            return instance;
        }

        private BrandingLocator () {}

        /**
         * As get_default(), against explicit values rather than the real
         * environment and filesystem. internal so a test can drive every
         * branch of the resolution order against fixtures, the same reason
         * Desktop.build_candidates and WorkflowLocator.layer_dirs
         * are internal statics rather than only reachable through get_default().
         */
        internal static BrandingLocator resolve (string? env_override, string pointer_file,
                                                  string root_base, string build_default) {
            var locator = new BrandingLocator ();

            if (env_override != null && env_override.strip () != "") {
                locator.root_dir = env_override.strip ();
                locator.name = Path.get_basename (locator.root_dir);
                return locator;
            }

            var pointed = read_pointer (pointer_file);
            if (pointed != null) {
                locator.name = pointed;
                locator.root_dir = Path.build_filename (root_base, pointed);
                return locator;
            }

            if (build_default.strip () != "") {
                locator.root_dir = build_default.strip ();
                locator.name = Path.get_basename (locator.root_dir);
                return locator;
            }

            return locator;   // nothing configured
        }

        /**
         * The example branding for the first desktop id that has one, or the
         * reference one when none does, so a dev build always has something.
         */
        internal static string example_for (string examples_dir, string[] desktop_ids) {
            foreach (var id in desktop_ids) {
                var dir = Path.build_filename (examples_dir, id);
                if (FileUtils.test (Path.build_filename (dir, "branding.conf"), FileTest.EXISTS)) return dir;
            }
            return Path.build_filename (examples_dir, "regolith");
        }

        /** The pointer file's one line, trimmed, or null if absent/blank. */
        private static string? read_pointer (string file) {
            string contents;
            try {
                FileUtils.get_contents (file, out contents);
            } catch (Error e) {
                return null;   // no pointer file, or unreadable — same answer
            }
            var trimmed = contents.strip ();
            return trimmed == "" ? null : trimmed;
        }
    }
}
