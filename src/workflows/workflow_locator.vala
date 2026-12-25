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
     * Finds the workflows for the active branding and the running desktop.
     *
     * Four layers are consulted, lowest priority first, and the results are
     * unioned so a user-installed workflow appears next to the built-in ones.
     * One with the same name as a lower layer's replaces it — see overlay():
     *
     *     BrandingLocator root/workflows/            the branding's own, flat
     *     $XDG_DATA_DIRS/linux-onboarding/<id>/      distro packages
     *     $XDG_CONFIG_DIRS/linux-onboarding/<id>/    sysadmin (/etc/xdg)
     *     $XDG_CONFIG_HOME/linux-onboarding/<id>/    the user, and marketplace installs
     *
     * In the last three, <id> is the active branding's name and also the
     * best-matching desktop id. The desktop is what lets one set of GNOME
     * workflows serve every distro that ships GNOME, and gives each session its
     * own set on a machine with more than one. See layer_dirs().
     */
    public class WorkflowLocator : GLib.Object {

        private const string WORKFLOWS = "workflows";

        private BrandingLocator branding = BrandingLocator.get_default ();
        private string[] desktop_ids;

        /**
         * `wm_id` is SessionProbe.window_manager(). Passed in rather than asked
         * for, so that finding files does not depend on the platform registry.
         */
        public WorkflowLocator (string wm_id = "") {
            desktop_ids = Desktop.workflow_ids (Desktop.get_default ().candidates, wm_id);
        }

        public Gee.ArrayList<Workflow> load () {
            var all = new Gee.ArrayList<Workflow> ();

            if (branding.root_dir != null)
                load_dir_if_exists (all, Path.build_filename (branding.root_dir, WORKFLOWS));

            foreach (var dir in Environment.get_system_data_dirs ())
                load_layer (all, Path.build_filename (dir, DATA_SUBDIR));
            foreach (var dir in Environment.get_system_config_dirs ())
                load_layer (all, Path.build_filename (dir, DATA_SUBDIR));
            load_layer (all, Path.build_filename (Environment.get_user_config_dir (), DATA_SUBDIR));

            message ("loaded %d workflow(s) for branding '%s', desktop [%s]", all.size,
                     branding.name ?? "none", string.joinv (", ", desktop_ids));
            return all;
        }

        private void load_layer (Gee.ArrayList<Workflow> into, string root) {
            var layer = new Gee.ArrayList<Workflow> ();
            foreach (var dir in layer_dirs (root, branding.name, desktop_ids)) load_dir (layer, dir);
            overlay (into, layer);
        }

        /**
         * Adds a layer over the ones below it. A workflow with the same name as
         * one already there takes its place in the list, so installing a newer
         * copy of a bundled workflow updates it rather than showing it twice.
         *
         * Only between layers. Two in the same layer were both put there by the
         * same person, and dropping either would be hiding what they installed.
         */
        internal static void overlay (Gee.ArrayList<Workflow> into, Gee.ArrayList<Workflow> layer) {
            int below = into.size;
            foreach (var workflow in layer) {
                bool replaced = false;
                for (int i = 0; i < below && !replaced; i++) {
                    if (into[i].name != workflow.name) continue;
                    message ("'%s' from %s replaces %s", workflow.name, workflow.source, into[i].source);
                    into[i] = workflow;
                    replaced = true;
                }
                if (!replaced) into.add (workflow);
            }
        }

        /**
         * The directories to read under one layer's root: the branding's, then
         * the first desktop id that has one.
         *
         * The branding's own name is skipped in that walk rather than ending it.
         * Otherwise an "ubuntu" branding with a single file in ubuntu/ would
         * hide everything in gnome/. "default" is a last resort, read only when
         * nothing else matched.
         *
         * Static, so a test can drive it with a fixture directory and any
         * session it likes.
         */
        internal static string[] layer_dirs (string root, string? branding_name, string[] ids) {
            string[] result = {};

            if (branding_name != null) {
                var own = Path.build_filename (root, branding_name);
                if (FileUtils.test (own, FileTest.IS_DIR)) result += own;
            }

            foreach (var id in ids) {
                if (id == branding_name) continue;
                if (id == Desktop.FALLBACK_ID && result.length > 0) continue;
                var dir = Path.build_filename (root, id);
                if (FileUtils.test (dir, FileTest.IS_DIR)) {
                    result += dir;
                    break;
                }
            }
            return result;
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
