# filename: data/meson.build
#
# The launcher entry. Not the icon that goes with it any more: that comes out
# of a branding directory, and branding is a separate package now (see
# docs/DISTRO-GUIDE.md). A distro's branding package installs its own logo.png
# to datadir/icons/hicolor/512x512/apps/<app_id>.png; this package has no
# branding directory to source one from by default, so it installs none.

desktop_file = app_id + '.desktop'

install_data(
  desktop_file,
  install_dir: get_option('datadir') / 'applications',
)
