#!/bin/sh
# Control only. Desktop modules and system integrations are separate choices.
set -eu
root=$(dirname "$(realpath "$0")")
parent=$(dirname "$root")
case ${1:-} in
    --deps)
        shift
        sudo pacman -S --needed git make rust python quickshell qt6-svg qt6-wayland ;;
    --user-only) shift ;;
    --help|-h) echo 'Usage: ./install.sh [--deps | --user-only] [--source DIRECTORY_OR_GITHUB_OWNER]'; exit ;;
esac
if [ "$#" -eq 0 ] && [ -d "$parent/revelation-core/.git" ]; then
    set -- --source "$parent"
elif [ "$#" -eq 0 ] && [ -e "$root/.git" ]; then
    origin=$(git -C "$root" remote get-url origin 2>/dev/null || :)
    owner=$(printf '%s\n' "$origin" | sed -En 's#^(https://github.com/|git@github.com:)([A-Za-z0-9-]+)/revelation-control(\.git)?/?$#\2#p')
    if [ -n "$owner" ]; then set -- --source "https://github.com/$owner"; fi
fi
make -C "$root" control-bundle
exec "$root/target/kiroshi-control.run" install "$@"
