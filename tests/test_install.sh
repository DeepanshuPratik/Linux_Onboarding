#!/usr/bin/env bash
#
# linux-onboarding-install against a fake marketplace: curl and the app are
# stubs, so nothing here touches the network or the real config.
#
#     tests/test_install.sh data/linux-onboarding-install

set -u
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/share/ubuntu"

# The two fixed system paths are pointed at fixtures; nothing else is altered.
sed -e "s#^BRANDING_ROOT_BASE=.*#BRANDING_ROOT_BASE=$work/share#" \
    -e "s#^BRANDING_POINTER_FILE=.*#BRANDING_POINTER_FILE=$work/pointer#" \
    "$1" > "$work/install"

printf '[Marketplace]\nRepo=acme/market\n' > "$work/share/ubuntu/branding.conf"

cat > "$work/index.json" <<'JSON'
{"desktops": {
  "gnome": [{"id": "nav", "name": "Nav", "steps": 1, "files": ["nav.json", "assets/a.png"]}],
  "evil":  [{"id": "../../victim", "name": "Evil", "steps": 1, "files": ["x.json"]}]
}}
JSON

cat > "$work/bin/curl" <<'SH'
#!/usr/bin/env bash
out=""
while [[ $# -gt 0 ]]; do
  case $1 in -o) out=$2; shift ;; esac
  url=$1; shift
done
echo "$url" >> "$WORK/urls"
if [[ $url == */index.json ]]; then cat "$WORK/index.json"; else echo '{}' > "$out"; fi
SH
cat > "$work/bin/linux-onboarding" <<'SH'
#!/usr/bin/env bash
echo "$XDG_CURRENT_DESKTOP ${I3SOCK-unset} ${SWAYSOCK-unset}" > "$WORK/session"
exit "${APP_EXIT:-0}"
SH
chmod +x "$work/bin/"*

export WORK=$work PATH="$work/bin:$PATH" XDG_CONFIG_HOME="$work/config"
export XDG_CURRENT_DESKTOP=sway SWAYSOCK=/s I3SOCK=/i
unset LINUX_ONBOARDING_BRANDING_DIR
installed="$work/config/linux-onboarding/gnome/nav"
failures=0

check() {
  local what=$1; shift
  if "$@"; then echo "ok: $what"; else echo "FAILED: $what"; failures=$((failures + 1)); fi
}
run() { bash "$work/install" "$@" > "$work/out" 2>&1; }
fails() { ! "$@"; }

check "without an active branding it installs" run gnome --all
check "from the default marketplace" grep -q '/DeepanshuPratik/onboarding-marketplace/main/index.json' "$work/urls"
rm -rf "$installed"

mkdir "$work/share/plain"
printf '[Branding]\nName=Plain\n' > "$work/share/plain/branding.conf"
echo plain > "$work/pointer"
check "a branding without a marketplace does not get the default" fails run gnome --all
check "and says why" grep -q 'names no \[Marketplace\] Repo=' "$work/out"

echo ubuntu > "$work/pointer"
check "an ubuntu branding can install gnome workflows" run gnome --all
check "into the gnome folder" test -f "$installed/nav.json" -a -f "$installed/assets/a.png"
check "from the active branding's marketplace" grep -q '/acme/market/main/workflows/gnome/nav/nav.json' "$work/urls"
check "checked as a gnome session" grep -qx 'gnome unset unset' "$work/session"
check "an existing workflow is not replaced" fails run gnome nav
check "unless forced" run gnome nav --force

rm -rf "$installed"
APP_EXIT=1 check "a workflow the app refuses is an error" fails run gnome nav
check "and is removed again" test ! -e "$installed"

mkdir -p "$work/config/linux-onboarding/evil" "$work/config/victim"
touch "$work/config/victim/keep"
check "an id from the index cannot escape the config folder" fails run evil --all --force
check "and nothing outside it is touched" test "$(ls "$work/config/victim")" = keep

exit $((failures > 0))
