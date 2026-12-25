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

namespace linux_onboarding.Tests {

    /**
     * Finding workflows on disk, in both layouts.
     *
     * The marketplace gives each workflow its own folder, so that its images
     * cannot collide with another author's:
     *
     *     workflows/gnome/navigation/navigation.json
     *     workflows/gnome/navigation/assets/keys.png
     *
     * Discovery used to read only the `*.json` sitting directly in the desktop
     * directory, so nothing in that shape was ever found. The flat layout is
     * what every existing install and the bundled branding use, so both have to
     * work — and a workflow's images resolve against **its own** directory,
     * which is the whole reason the folder exists.
     */

    private string locator_tmpdir () {
        try {
            return DirUtils.make_tmp ("onboarding-locator-XXXXXX");
        } catch (Error e) {
            Test.message ("cannot make a temp dir: %s", e.message);
            Test.fail ();
            return "/tmp";
        }
    }

    private void write_workflow (string dir, string filename, string name, string? image) {
        DirUtils.create_with_parents (dir, 0755);
        var img = image == null ? "" : ", \"image\": \"%s\"".printf (image);
        var json = """{"version": 1, "desktop": "gnome", "workflows": [
            {"name": "%s", "description": "d", "steps": [
              {"key_id": "<> a", "heading": "h", "description": "d"%s}]}]}"""
            .printf (name, img);
        try {
            FileUtils.set_contents (Path.build_filename (dir, filename), json);
        } catch (Error e) {
            Test.message ("cannot write %s: %s", filename, e.message);
            Test.fail ();
        }
    }

    private Gee.ArrayList<Workflow> load_from (string desktop_dir) {
        var found = new Gee.ArrayList<Workflow> ();
        // load_dir is internal rather than private precisely so this can drive
        // it: the alternative is a test that needs a real desktop and an XDG
        // directory to find out which layouts are discoverable.
        new WorkflowLocator ().load_dir (found, desktop_dir);
        return found;
    }

    /** The layout every existing install has. */
    private void test_locator_finds_flat_workflows () {
        var root = locator_tmpdir ();
        write_workflow (root, "01-navigation.json", "Flat", null);

        var found = load_from (root);
        check_int ("one workflow", found.size, 1);
        if (found.size == 1) check_str ("name", found[0].name, "Flat");
    }

    /** The layout the marketplace uses. */
    private void test_locator_finds_workflow_in_its_own_folder () {
        var root = locator_tmpdir ();
        write_workflow (Path.build_filename (root, "navigation"), "navigation.json", "Nested", null);

        var found = load_from (root);
        check_int ("one workflow", found.size, 1);
        if (found.size == 1) check_str ("name", found[0].name, "Nested");
    }

    /**
     * The point of the folder: a workflow's images resolve against the folder
     * that holds it, so two authors can both ship `assets/keys.png`.
     */
    private void test_locator_images_resolve_beside_their_own_json () {
        var root = locator_tmpdir ();
        var dir = Path.build_filename (root, "navigation");
        write_workflow (dir, "navigation.json", "Nested", "assets/keys.png");

        var found = load_from (root);
        check_int ("one workflow", found.size, 1);
        if (found.size == 1) {
            check_str ("image base is the workflow's own folder", found[0].base_dir, dir);
        }
    }

    /** Both shapes at once, which is what an install that grew over time looks like. */
    private void test_locator_finds_both_layouts_together () {
        var root = locator_tmpdir ();
        write_workflow (root, "01-flat.json", "Flat", null);
        write_workflow (Path.build_filename (root, "nested"), "nested.json", "Nested", null);

        var found = load_from (root);
        check_int ("both", found.size, 2);
    }

    /**
     * One level, not arbitrary depth. A user's stray directory under their
     * workflows folder is not a workflow, and walking into everything invites
     * scanning whatever someone happens to have put there.
     */
    private void test_locator_does_not_recurse_further () {
        var root = locator_tmpdir ();
        write_workflow (Path.build_filename (root, "too/deep"), "deep.json", "TooDeep", null);

        check_int ("nothing found two levels down", load_from (root).size, 0);
    }

    /**
     * A folder holding several JSONs is somebody's own directory, not a
     * marketplace workflow — the marketplace allows exactly one. Reading all of
     * them would be a surprising amount of guessing.
     */
    private void test_locator_ignores_a_folder_with_several_jsons () {
        var root = locator_tmpdir ();
        var dir = Path.build_filename (root, "scratch");
        write_workflow (dir, "one.json", "One", null);
        write_workflow (dir, "two.json", "Two", null);

        check_int ("skipped", load_from (root).size, 0);
    }

    /** Order is stable, so an NN- prefix still controls how the catalogue lists. */
    private void test_locator_order_is_stable () {
        var root = locator_tmpdir ();
        write_workflow (root, "02-second.json", "Second", null);
        write_workflow (root, "01-first.json", "First", null);
        write_workflow (Path.build_filename (root, "03-third"), "03-third.json", "Third", null);

        var found = load_from (root);
        check_int ("three", found.size, 3);
        if (found.size == 3) {
            check_str ("first",  found[0].name, "First");
            check_str ("second", found[1].name, "Second");
            check_str ("third",  found[2].name, "Third");
        }
    }

    /** An installed copy of a bundled workflow updates it in place. */
    private void test_locator_same_name_replaces_lower_layer () {
        var bundled = locator_tmpdir ();
        write_workflow (bundled, "01.json", "Getting Around", null);
        write_workflow (bundled, "02.json", "Windows", null);
        var user = locator_tmpdir ();
        write_workflow (Path.build_filename (user, "getting-around"), "getting-around.json", "Getting Around", null);
        write_workflow (Path.build_filename (user, "extra"), "extra.json", "Extra", null);

        var all = load_from (bundled);
        WorkflowLocator.overlay (all, load_from (user));

        string[] names = {};
        foreach (var w in all) names += w.name;
        check_str ("order kept, nothing twice", string.joinv (", ", names), "Getting Around, Windows, Extra");
        check_str ("the installed copy won", all[0].base_dir, Path.build_filename (user, "getting-around"));
    }

    /** Two the user installed side by side are both theirs to keep. */
    private void test_locator_same_name_within_a_layer_is_kept () {
        var user = locator_tmpdir ();
        write_workflow (Path.build_filename (user, "a"), "a.json", "Windows", null);
        write_workflow (Path.build_filename (user, "b"), "b.json", "Windows", null);

        var all = new Gee.ArrayList<Workflow> ();
        WorkflowLocator.overlay (all, load_from (user));
        check_int ("both", all.size, 2);
    }

    /** Which folders a session reads, given the folders that exist under a layer. */
    private void check_layer (string what, string[] existing, string? branding,
                              string xdg_current_desktop, string wm, string expected) {
        var root = locator_tmpdir ();
        foreach (var id in existing)
            DirUtils.create_with_parents (Path.build_filename (root, id), 0755);

        var ids = Desktop.workflow_ids (Desktop.build_candidates (xdg_current_desktop), wm);
        string[] names = {};
        foreach (var dir in WorkflowLocator.layer_dirs (root, branding, ids))
            names += Path.get_basename (dir);
        check_str (what, string.joinv (" ", names), expected);
    }

    private const string REGOLITH_I3 = "Regolith:GNOME-Flashback:GNOME";

    private void test_locator_desktop_gnome () {
        check_layer ("Ubuntu falls through to gnome", {"gnome", "sway"}, "ubuntu", "ubuntu:GNOME", "", "gnome");
        check_layer ("the branding's folder does not hide gnome",
                     {"ubuntu", "gnome"}, "ubuntu", "ubuntu:GNOME", "", "ubuntu gnome");
        check_layer ("plain GNOME reads gnome once", {"gnome", "default"}, "gnome", "GNOME", "", "gnome");
        check_layer ("no branding still gets the desktop's", {"gnome"}, null, "GNOME", "", "gnome");
    }

    /** GNOME is announced in all of these, and its shortcuts do nothing in any. */
    private void test_locator_desktop_tiling_wm_skips_gnome () {
        check_layer ("Regolith on i3", {"gnome"}, "regolith", REGOLITH_I3, "i3", "");
        check_layer ("Regolith on i3 reads i3", {"gnome", "i3"}, "regolith", REGOLITH_I3, "i3", "i3");
        check_layer ("another branding on Regolith",
                     {"gnome", "i3", "regolith"}, "acme", REGOLITH_I3, "i3", "regolith");
        check_layer ("Regolith on sway", {"gnome", "sway"}, "regolith-wayland",
                     "Regolith-Wayland:GNOME:sway", "sway", "sway");
        check_layer ("plain sway", {"gnome", "sway"}, "acme", "sway", "sway", "sway");
    }

    private void test_locator_desktop_default_is_last_resort () {
        check_layer ("used when nothing matches", {"default", "gnome"}, "acme", "XFCE", "", "default");
        check_layer ("not added to a match", {"default", "acme"}, "acme", "XFCE", "", "acme");
    }

    public void register_locator () {
        Test.add_func ("/locator/same-name-replaces-lower-layer", test_locator_same_name_replaces_lower_layer);
        Test.add_func ("/locator/same-name-within-a-layer-is-kept", test_locator_same_name_within_a_layer_is_kept);
        Test.add_func ("/locator/desktop-gnome", test_locator_desktop_gnome);
        Test.add_func ("/locator/desktop-tiling-wm-skips-gnome", test_locator_desktop_tiling_wm_skips_gnome);
        Test.add_func ("/locator/desktop-default-is-last-resort", test_locator_desktop_default_is_last_resort);
        Test.add_func ("/locator/flat", test_locator_finds_flat_workflows);
        Test.add_func ("/locator/own-folder", test_locator_finds_workflow_in_its_own_folder);
        Test.add_func ("/locator/images-beside-json", test_locator_images_resolve_beside_their_own_json);
        Test.add_func ("/locator/both-layouts", test_locator_finds_both_layouts_together);
        Test.add_func ("/locator/one-level-only", test_locator_does_not_recurse_further);
        Test.add_func ("/locator/folder-with-several-jsons", test_locator_ignores_a_folder_with_several_jsons);
        Test.add_func ("/locator/stable-order", test_locator_order_is_stable);
    }
}
