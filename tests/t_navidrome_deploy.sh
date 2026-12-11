#!/bin/sh
# The Navidrome Deploy step copies only the binary to DEPLOY_TARGET and keeps
# the console log short (no per-file progress): runs the real step with a stub
# rsync that records its arguments.
# Usage: tests/t_navidrome_deploy.sh [<pipeline dir>]
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-$(dirname "$here")}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/navidrome.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
python3 -I "$here/extract_sh_steps.py" block "$root/pipeline_navidrome_build_deploy.groovy" Deploy > "$tmp/block.sh" || exit 1
: > "$tmp/navidrome"
(
    cd "$tmp" || exit 1
    rsync() { printf '%s\n' "$@" > "$tmp/args"; }
    # shellcheck disable=SC2034 # read by the sourced step
    DEPLOY_TARGET=deploy@192.0.2.10:/srv/music/
    # shellcheck disable=SC1091
    . "$tmp/block.sh"
) || { echo "FAIL: deploy step failed"; exit 1; }
fail=0
grep -qx -- '--progress' "$tmp/args" && { echo "FAIL: rsync runs with --progress"; fail=1; }
grep -qx 'navidrome' "$tmp/args" || { echo "FAIL: the binary is not copied"; fail=1; }
[ "$(tail -n 1 "$tmp/args")" = deploy@192.0.2.10:/srv/music/ ] || { echo "FAIL: DEPLOY_TARGET is not the destination"; fail=1; }
[ "$fail" -eq 0 ] && echo PASS
exit "$fail"
