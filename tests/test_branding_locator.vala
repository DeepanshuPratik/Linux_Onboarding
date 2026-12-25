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
     * BrandingLocator.resolve: which of env var / pointer file / compile-time
     * default wins, driven against fixtures rather than the real environment.
     */

    private string branding_locator_tmpdir () {
        try {
            return DirUtils.make_tmp ("onboarding-branding-locator-XXXXXX");
        } catch (Error e) {
            Test.message ("cannot make a temp dir: %s", e.message);
            Test.fail ();
            return "/tmp";
        }
    }

    private string missing_pointer_file (string dir) {
        return Path.build_filename (dir, "no-such-pointer-file");
    }

    /** The runtime override wins over everything else. */
    private void test_branding_locator_env_override_wins () {
        var locator = BrandingLocator.resolve (
            "/opt/my-branding", missing_pointer_file (branding_locator_tmpdir ()),
            "/usr/share/linux-onboarding/branding", "/opt/build-default");

        check_str ("root is the override", locator.root_dir, "/opt/my-branding");
        check_str ("name is its basename", locator.name, "my-branding");
    }

    /** The pointer file, trimmed, names the active branding under root_base. */
    private void test_branding_locator_pointer_file_wins_over_build_default () {
        var dir = branding_locator_tmpdir ();
        var pointer = Path.build_filename (dir, "pointer");
        try {
            FileUtils.set_contents (pointer, "  gnome  \n");
        } catch (Error e) {
            Test.message ("cannot write pointer file: %s", e.message);
            Test.fail ();
        }

        var locator = BrandingLocator.resolve (null, pointer, "/usr/share/linux-onboarding/branding", "/opt/build-default");

        check_str ("name", locator.name, "gnome");
        check_str ("root", locator.root_dir, "/usr/share/linux-onboarding/branding/gnome");
    }

    /** An empty pointer file is the same as no pointer file at all. */
    private void test_branding_locator_blank_pointer_file_is_ignored () {
        var dir = branding_locator_tmpdir ();
        var pointer = Path.build_filename (dir, "pointer");
        try {
            FileUtils.set_contents (pointer, "   \n");
        } catch (Error e) {
            Test.message ("cannot write pointer file: %s", e.message);
            Test.fail ();
        }

        var locator = BrandingLocator.resolve (null, pointer, "/usr/share/linux-onboarding/branding", "/opt/build-default");

        check_str ("falls through to the build default", locator.root_dir, "/opt/build-default");
    }

    /** No pointer file at all falls through to the compile-time default. */
    private void test_branding_locator_falls_through_to_build_default () {
        var locator = BrandingLocator.resolve (
            null, missing_pointer_file (branding_locator_tmpdir ()),
            "/usr/share/linux-onboarding/branding", "/opt/build-default");

        check_str ("root is the build default", locator.root_dir, "/opt/build-default");
        check_str ("name is its basename", locator.name, "build-default");
    }

    /** Nothing configured anywhere is not an error — just nothing active. */
    private void test_branding_locator_nothing_configured () {
        var locator = BrandingLocator.resolve (
            null, missing_pointer_file (branding_locator_tmpdir ()),
            "/usr/share/linux-onboarding/branding", "");

        check_str ("no root", locator.root_dir, null);
        check_str ("no name", locator.name, null);
    }

    /** A -Ddev=true build loads the example for the desktop it runs on. */
    private void test_branding_locator_example_for_desktop () {
        var dir = branding_locator_tmpdir ();
        foreach (var name in new string[] {"gnome", "regolith"}) {
            var example = Path.build_filename (dir, name);
            DirUtils.create_with_parents (example, 0755);
            try {
                FileUtils.set_contents (Path.build_filename (example, "branding.conf"), "");
            } catch (Error e) {
                Test.message ("cannot write branding.conf: %s", e.message);
                Test.fail ();
            }
        }

        string[,] cases = {
            {"ubuntu:GNOME", "gnome"},
            {"Regolith:GNOME-Flashback:GNOME", "regolith"},
            {"XFCE", "regolith"}
        };
        for (int i = 0; i < cases.length[0]; i++) {
            var picked = BrandingLocator.example_for (dir, Desktop.build_candidates (cases[i, 0]));
            check_str (cases[i, 0], Path.get_basename (picked), cases[i, 1]);
        }
    }

    public void register_branding_locator () {
        Test.add_func ("/branding-locator/example-for-desktop", test_branding_locator_example_for_desktop);
        Test.add_func ("/branding-locator/env-override-wins", test_branding_locator_env_override_wins);
        Test.add_func ("/branding-locator/pointer-file-wins-over-build-default", test_branding_locator_pointer_file_wins_over_build_default);
        Test.add_func ("/branding-locator/blank-pointer-file-is-ignored", test_branding_locator_blank_pointer_file_is_ignored);
        Test.add_func ("/branding-locator/falls-through-to-build-default", test_branding_locator_falls_through_to_build_default);
        Test.add_func ("/branding-locator/nothing-configured", test_branding_locator_nothing_configured);
    }
}
