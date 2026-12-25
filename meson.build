project('linux-onboarding', 'vala', version: '1.13.1')

# 2. Import Modules
gnome = import('gnome')
fs = import('fs')

# The application id. Deliberately reverse-DNS and deliberately not the binary
# basename: GNOME's lookup of an app_id against installed desktop files is
# loose enough that a spike binary named `obs` inherited OBS Studio's stored
# permissions, so a generic token is a real hazard here.
#
# GTK3 takes the Wayland app_id from the program name (verified on 3.24.41:
# xdg_toplevel.set_app_id carries g_get_prgname(), not the GApplication id), so
# src/main.vala sets the program name to this string, and data/ installs a
# desktop file named after it. All three have to agree.
app_id = 'org.linux.Onboarding'

# Nothing enforces that agreement at runtime — the compositor compares strings
# and simply finds nothing on a mismatch. The symptom is a consent dialog on
# every launch on a GNOME machine, which no build and no test here would catch,
# so the two halves are compared at configure time instead.
if not fs.read('src/Constants.vala').contains('APP_ID = "' + app_id + '"')
  error(
    'app_id mismatch: meson.build says \'' + app_id + '\' but src/Constants.vala ' +
    'does not declare APP_ID = "' + app_id + '". These must stay in step, along ' +
    'with data/' + app_id + '.desktop — see docs/DISTRO-GUIDE.md.',
  )
endif

project_sources = []
subdir('src')
subdir('src/branding')
subdir('src/flow')
subdir('src/keys')
subdir('src/platforms')
subdir('src/services')
subdir('src/session')
subdir('src/slides')
subdir('src/workflows')

project_resources = gnome.compile_resources(
  'project-resources',
  'data/app.gresource.xml',
  source_dir: 'data'
)

# Branding is a separate package now (see docs/DISTRO-GUIDE.md): a distro's
# branding package installs to BrandingLocator's fixed filesystem path and
# depends on this one, rather than this build compiling one in. -DBranding_dir
# is therefore optional — empty is the normal, packaged case — and only bakes
# in a *default* BrandingLocator falls back to, for running straight against
# one example/branding/<name>/ while developing.
build_branding_dir = get_option('Branding_dir')
if build_branding_dir != ''
  if not build_branding_dir.startswith('/')
    build_branding_dir = meson.project_source_root() / build_branding_dir
  endif

  if not fs.is_dir(build_branding_dir) or not fs.exists(build_branding_dir / 'branding.conf')
    available_brandings = run_command(
      'python3', '-c',
      'import os,sys; root=sys.argv[1]; print(", ".join(sorted(d for d in os.listdir(root) if os.path.isfile(os.path.join(root,d,"branding.conf")))))',
      meson.project_source_root() / 'example/branding',
      check: true,
    ).stdout().strip()
    error(
      '-DBranding_dir=' + get_option('Branding_dir') + ' is not a branding directory ' +
      '(no such directory, or it has no branding.conf).\n' +
      '\n' +
      'Available under example/branding/: ' + available_brandings + '\n' +
      '\n' +
      'Check for a typo, or point -DBranding_dir at your own branding directory ' +
      '— see example/branding/README.md.'
    )
  endif
  message('Branding_dir (compile-time default): ' + build_branding_dir)
endif

# A switch of its own rather than following buildtype: meson's default is
# debug, so a plain setup-and-install would ship the examples.
dev_examples_dir = ''
if get_option('dev')
  if build_branding_dir != ''
    error('-Ddev=true picks an example branding itself; do not also pass -DBranding_dir.')
  endif
  dev_examples_dir = meson.project_source_root() / 'example/branding'
  message('Development build: loading examples from ' + dev_examples_dir)
endif

branding_build_default_vala = configure_file(
  input: 'src/branding/branding_build_default.vala.in',
  output: 'branding_build_default.vala',
  configuration: {
    'BUILD_BRANDING_DIR': build_branding_dir,
    'DEV_EXAMPLES_DIR': dev_examples_dir,
  },
)
project_sources += branding_build_default_vala

subdir('data')

add_project_arguments(['--pkg', 'GtkLayerShell-0.1'], language: 'vala')
add_project_arguments(['--pkg', 'posix'], language: 'vala')

layer_shell_dep = meson.get_compiler('c').find_library('gtk-layer-shell', required: true)
app_deps = [dependency('gio-unix-2.0')]
app_deps += dependency('json-glib-1.0')
# palette.vala linearises sRGB channels with Math.pow.
app_deps += meson.get_compiler('c').find_library('m', required: false)
app_deps += dependency('atk')
app_deps += dependency('cairo-gobject')
app_deps += dependency('gdk-3.0')
# x11/focus.vala calls Xlib directly; GDK will not focus a window like ours.
app_deps += dependency('gdk-x11-3.0')
app_deps += dependency('x11')
app_deps += dependency('gdk-pixbuf-2.0')
app_deps += dependency('gio-2.0')
app_deps += dependency('glib-2.0')
app_deps += dependency('gobject-2.0')
app_deps += dependency('gtk+-3.0')
app_deps += dependency('pango')
app_deps += dependency('x11')
app_deps += dependency('libhandy-1')
app_deps += dependency('webkit2gtk-4.1')

app_deps += layer_shell_dep
app_deps += dependency('gee-0.8')
app_deps += dependency('json-glib-1.0')

# No @MARKETPLACE_REPO@ substitution here any more: the script reads the
# active branding's own branding.conf for that at runtime instead, so a plain
# install is enough.
install_data(
  'data/linux-onboarding-install',
  install_dir: get_option('bindir'),
  install_mode: 'rwxr-xr-x',
)

executable(
  'linux-onboarding',
  project_sources,
  project_resources,
  dependencies: app_deps,
  install: true
)

# ---- tests ----------------------------------------------------------------
#
# `meson test -C build`. The cases live in tests/; the code they exercise is
# compiled straight into the test binary rather than linked from a library.
# The app builds one executable out of `project_sources`, which includes
# main.vala, so a test binary — which needs its own main () — cannot link that
# as it stands. Extracting a static library would mean splitting
# `project_sources` in every src/*/meson.build and re-pointing the executable
# at it: a change across the whole build for the sake of four files. Naming the
# files costs one line each and leaves every existing meson.build untouched.
# Promote this to a library if the covered surface ever outgrows a short list.
#
# Declared here, after add_project_arguments(), because meson derives a Vala
# target's generated C paths from the target's own directory — a target under
# tests/ cannot compile ../src/*.vala.
test_sources = []
subdir('tests')

# Pure, session-free code under test: no display, no compositor, no main loop.
# Observers, placers and dispatchers are deliberately absent — they need a live
# session, and a test that needs one is a test nobody runs.
test_sources += files(
  'src/Constants.vala',
  'src/branding/onboarding_state.vala',
  'src/branding/version.vala',
  'src/keys/key_spec.vala',
  'src/keys/key_synthesizer.vala',
  'src/keys/key_tables.vala',
  'src/keys/sanitise.vala',
  # KdeResolver's parsing: pure string work, and the only part of the KDE
  # platform that can be held to account without a Plasma machine.
  'src/platforms/kde/resolver.vala',
  # SwayResolver's variable expansion: the config-text-in, command-out core.
  'src/platforms/sway/resolver.vala',
  'src/services/binding_resolver.vala',
  # AssetLoader.fit_size: the demo slot's arithmetic, which is what keeps the
  # practice page the same size from one step to the next.
  'src/workflows/workflow.vala',
  # WorkflowLocator.load_dir: which layouts on disk are found at all.
  'src/workflows/workflow_locator.vala',
  'src/workflows/workflow_parser.vala',
  'src/branding/branding.vala',
  # BrandingLocator.resolve: which of env var / pointer file / compile-time
  # default (if any) wins. branding.vala and workflow_locator.vala both read
  # through it now.
  'src/branding/branding_locator.vala',
  # Palette's colour parsing and generated stylesheets. branding.vala comes with
  # it because Palette reads the distro's overrides from it; nothing in the suite
  # constructs a Branding with an active directory, so no real branding on disk
  # is needed.
  'src/branding/palette.vala',
  # KeySynthesizer.command_for asks Desktop which session it is in.
  'src/session/desktop.vala'
)
test_sources += branding_build_default_vala

# gdk-3.0 for the modifier masks in key_tables.vala; gtk+-3.0 because the
# project-wide `--pkg GtkLayerShell-0.1` pulls in a vapi declared against Gtk.
test_deps = [
  dependency('glib-2.0'),
  dependency('gobject-2.0'),
  dependency('gdk-3.0'),
  dependency('gtk+-3.0'),
  # branding.vala's slide list is a Gee collection.
  dependency('gee-0.8'),
  # palette.vala linearises sRGB channels with Math.pow.
  meson.get_compiler('c').find_library('m', required: false),
  # workflow.vala's Workflow holds its steps as a Json.Array.
  dependency('json-glib-1.0')
]

unit_tests = executable(
  'unit-tests',
  test_sources,
  dependencies: test_deps,
  install: false
)

# TAP so meson names each failing case instead of reporting one pass/fail for
# the lot, which is what makes the suite worth adding cases to.
test('unit', unit_tests, args: ['--tap'], protocol: 'tap')

# The install script, against stubs for curl and the app. jq is a runtime need
# of the script, not of the build, so without it the test is left out.
if find_program('jq', required: false).found()
  test('install-script', find_program('tests/test_install.sh'),
       args: files('data/linux-onboarding-install'))
endif
