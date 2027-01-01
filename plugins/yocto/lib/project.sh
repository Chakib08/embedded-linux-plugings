# Sourced by the plugin's scripts: finds the workspace and loads its yocto-project.conf.
# load_project [workspace]: the argument, else $YOCTO_WORKSPACE, else the current directory or a parent of it, else the
# only workspace directly under $HOME.

project_error() { echo "Error: $*" >&2; exit 1; }

load_project() {
    local dir="${1:-${YOCTO_WORKSPACE:-}}" key
    if [ -z "$dir" ]; then
        dir="$PWD"
        while [ "$dir" != / ] && [ ! -f "$dir/yocto-project.conf" ]; do dir="$(dirname "$dir")"; done
    fi
    if [ "$dir" = / ]; then
        local found=()
        mapfile -t found < <(compgen -G "$HOME/*/yocto-project.conf")
        [ "${#found[@]}" -gt 0 ] || project_error "no workspace with a yocto-project.conf found (see the yocto-fetch-build skill)"
        [ "${#found[@]}" -eq 1 ] || project_error "several workspaces, choose one with -w: $(dirname "${found[@]}" | xargs)"
        dir="$(dirname "${found[0]}")"
    fi
    [ -f "$dir/yocto-project.conf" ] || project_error "$dir has no yocto-project.conf"
    WORKSPACE="$(realpath "$dir")"

    unset PROJECT CONTAINER MACHINE IMAGE SETUP BUILD_DIR TARGET IMAGE_NAME_COMMAND
    # shellcheck source=/dev/null
    . "$WORKSPACE/yocto-project.conf"
    for key in PROJECT CONTAINER MACHINE IMAGE SETUP TARGET IMAGE_NAME_COMMAND; do
        [ -n "${!key:-}" ] || project_error "$key is not set in $WORKSPACE/yocto-project.conf"
    done
    BUILD_DIR="${BUILD_DIR:-build-$MACHINE}"
}
