#!/bin/sh
# Upstream sources are built only from a release tag that still points at the
# expected commit: every checkout in the pipelines names a tag and a full
# commit id, and the real pinnedCheckout step fails on a moved tag.
# Needs git. Usage: tests/t_pinned_checkout.sh [<pipeline dir>]
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-$(dirname "$here")}
fail=0
for f in pipeline_tools_build_deploy.groovy pipeline_navidrome_build_deploy.groovy pipeline_feishin_build_deploy.groovy; do
    if grep -nE "shallowCheckout|checkoutTool|scmGit" "$root/$f"; then
        echo "FAIL: $f checks out a branch head"
        fail=1
    fi
    if [ ! -f "$root/$f" ]; then
        echo "FAIL: $f is missing"
        fail=1
        continue
    fi
    # every call, not just one per file: the tools job checks out three
    calls=$(grep -c "pinnedCheckout(" "$root/$f" || :)
    pinned=$(grep -cE "pinnedCheckout\('https://[^']+', 'v[^']+', '[0-9a-f]{40}'\)" "$root/$f" || :)
    if [ "$calls" -eq 0 ] || [ "$pinned" -ne "$calls" ]; then
        echo "FAIL: $f: $pinned of $calls checkouts are pinnedCheckout(url, tag, commit)"
        fail=1
    fi
done
if ! command -v git >/dev/null 2>&1; then
    echo "SKIP: the pinnedCheckout run needs git"
    [ "$fail" -eq 0 ] && exit 77
    exit 1
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/pin.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
if ! python3 -I "$here/extract_sh_steps.py" block "$root/vars/pinnedCheckout.groovy" > "$tmp/block.sh"; then
    echo "FAIL: no pinnedCheckout step"
    exit 1
fi
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
g() { git -C "$tmp/up" -c user.name=t -c user.email=t@example.invalid "$@"; }
git init -q "$tmp/up"
g commit -q --allow-empty -m one
first=$(g rev-parse HEAD)
g tag -a -m v1 v1
g commit -q --allow-empty -m two
second=$(g rev-parse HEAD)
run() {
    rm -rf "$tmp/ws"
    mkdir "$tmp/ws"
    (cd "$tmp/ws" && PIN_URL="file://$tmp/up" PIN_TAG=v1 PIN_COMMIT=$1 sh "$tmp/block.sh") > "$tmp/run.log" 2>&1
}
run "$first" || { echo "FAIL: the pinned tag at its commit is refused"; cat "$tmp/run.log"; fail=1; }
[ "$(git -C "$tmp/ws" rev-parse HEAD 2>/dev/null)" = "$first" ] || { echo "FAIL: the workspace is not at the pinned commit"; fail=1; }
g tag -f -a -m v1 v1 "$second" >/dev/null
run "$first" && { echo "FAIL: a moved tag is built"; fail=1; }
[ "$fail" -eq 0 ] && echo PASS
exit "$fail"
