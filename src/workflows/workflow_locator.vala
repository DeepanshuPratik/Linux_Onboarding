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
using Gee;

namespace linux_onboarding {

    /**
     * Finds the workflows that belong to the active branding.
     *
     * Four layers are consulted, lowest priority first, and the results are
     * unioned so a user-installed workflow appears next to the built-in ones:
     *
     *     BrandingLocator root/workflows/                 the branding's own
     *     $XDG_DATA_DIRS/linux-onboarding/<name>/          distro packages
     *     $XDG_CONFIG_DIRS/linux-onboarding/<name>/        sysadmin (/etc/xdg)
     *     $XDG_CONFIG_HOME/linux-onboarding/<name>/        the user, and marketplace installs
     *
     * All four are keyed by the active branding's name, not by desktop
     * environment. Branding used to be compiled in one-per-build, which is why
     * only the bundled layer used to skip a desktop id; now that it is a
     * separate package too, every layer names the same one thing: whichever
     * branding BrandingLocator resolves, if any. There is no fallthrough list
     * to walk — a name is either the one active branding or it is not — which
     * is what let the old desktop-candidate walk disappear entirely.
     *
     * No active branding (BrandingLocator finds none configured) means every
     * layer finds nothing, the same graceful empty catalogue a distro shipping
     * no workflows at all already produces.
     */
    public class WorkflowLocator : GLib.Object {

        private const string WORKFLOWS = "workflows";

        private BrandingLocator branding = BrandingLocator.get_default ();

        public Gee.ArrayList<Workflow> load () {
            var all = new Gee.ArrayList<Workflow> ();
            var name = branding.name;

            if (branding.root_dir != null)
                load_dir_if_exists (all, Path.build_filename (branding.root_dir, WORKFLOWS));

            if (name != null) {
                foreach (var dir in Environment.get_system_data_dirs ())
                    load_dir_if_exists (all, Path.build_filename (dir, DATA_SUBDIR, name));
                foreach (var dir in Environment.get_system_config_dirs ())
                    load_dir_if_exists (all, Path.build_filename (dir, DATA_SUBDIR, name));
                load_dir_if_exists (all, Path.build_filename (
                    Environment.get_user_config_dir (), DATA_SUBDIR, name));
            }

            message ("loaded %d workflow(s) for branding '%s'", all.size, name ?? "none");
            return all;
        }

        /** Directory a marketplace install should be copied into; shown in the UI. */
        public string user_install_dir () {
            return Path.build_filename (Environment.get_user_config_dir (),
                                        DATA_SUBDIR, branding.name ?? Desktop.FALLBACK_ID);
        }

        private void load_dir_if_exists (Gee.ArrayList<Workflow> into, string dir) {
            if (FileUtils.test (dir, FileTest.IS_DIR)) load_dir (into, dir);
        }

        /**
         * Everything in one directory, in both layouts.
         *
         * Flat — `01-navigation.json` — is what every existing install and the
         * branding's own bundle use. One folder per workflow —
         * `navigation/navigation.json` — is what the marketplace ships, so
         * that a workflow's images live beside it and two authors can both
         * ship `assets/keys.png` without colliding.
         *
         * **One level, not arbitrary depth.** This walks the user's config
         * directory; a folder they happen to have put there is not a workflow,
         * and recursing into everything would be a surprising amount of reading
         * somebody else's disk.
         *
         * Names are sorted together across both shapes, so an `NN-` prefix
         * still controls the order the catalogue lists them in whichever layout
         * a workflow arrived as.
         */
        internal void load_dir (Gee.ArrayList<Workflow> into, string dir) {
            var found = new Gee.ArrayList<string> ();   // sort keys
            var paths = new Gee.HashMap<string, string> ();

            try {
                var d = Dir.open (dir, 0);
                string? name;
                while ((name = d.read_name ()) != null) {
                    var child = Path.build_filename (dir, name);

                    if (name.has_suffix (".json")) {
                        found.add (name);
                        paths.set (name, child);
                        continue;
                    }

                    if (!FileUtils.test (child, FileTest.IS_DIR)) continue;

                    var own = workflow_in_folder (child, name);
                    if (own != null) {
                        found.add (name);
                        paths.set (name, own);
                    }
                }
            } catch (Error e) {
                warning ("Cannot list '%s': %s", dir, e.message);
                return;
            }

            found.sort ((a, b) => strcmp (a, b));

            foreach (var key in found) {
                var path = paths.get (key);
                string contents;
                try {
                    FileUtils.get_contents (path, out contents);
                } catch (Error e) {
                    warning ("Cannot read '%s': %s", path, e.message);
                    continue;
                }
                // The base directory is the one holding the JSON, so a workflow
                // in its own folder resolves `assets/x.png` against that folder
                // rather than against the desktop directory it shares with
                // everyone else.
                into.add_all (WorkflowParser.from_data (contents, Path.get_dirname (path), path));
            }
        }

        /**
         * The single JSON inside a workflow folder, or null if this is not one.
         *
         * A folder holding several JSONs is somebody's own directory rather
         * than a marketplace workflow — the marketplace allows exactly one per
         * folder — and reading all of them would be guessing.
         */
        private string? workflow_in_folder (string folder, string folder_name) {
            string? only = null;
            try {
                var d = Dir.open (folder, 0);
                string? name;
                while ((name = d.read_name ()) != null) {
                    if (!name.has_suffix (".json")) continue;
                    if (only != null) return null;          // more than one
                    only = Path.build_filename (folder, name);
                }
            } catch (Error e) {
                return null;
            }
            return only;
        }

    }
}
