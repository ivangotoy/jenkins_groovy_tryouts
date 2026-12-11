#!/bin/sh
# The Trivy build stamps the release tag into the binary (Trivy reports the
# version in app.ver, "dev" without it) and refuses a checkout that is not
# exactly at a tag: runs the real step under sh -e with stub go, upx and sudo.
# Needs git. Usage: tests/t_trivy_version.sh [<pipeline dir>]
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-$(dirname "$here")}
if ! command -v git >/dev/null 2>&1; then
    echo "SKIP: needs git"
    exit 77
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/trivy.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
python3 -I "$here/extract_sh_steps.py" block "$root/pipeline_tools_build_deploy.groovy" Trivy > "$tmp/block.sh" || exit 1
mkdir "$tmp/bin"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/go.args"\n' "$tmp" > "$tmp/bin/go"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/upx"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/sudo"
chmod +x "$tmp/bin/go" "$tmp/bin/upx" "$tmp/bin/sudo"
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
g() { git -C "$tmp/ws" -c user.name=t -c user.email=t@example.invalid "$@"; }
git init -q "$tmp/ws"
g commit -q --allow-empty -m one
g tag -a -m v0.77.0 v0.77.0
run() { (cd "$tmp/ws" && PATH="$tmp/bin:$PATH" sh -e "$tmp/block.sh") > "$tmp/run.log" 2>&1; }
fail=0
run || { echo "FAIL: the build at a release tag failed"; cat "$tmp/run.log"; fail=1; }
if ! grep -qx -- '-ldflags=-s -w -X github.com/aquasecurity/trivy/pkg/version/app.ver=0.77.0' "$tmp/go.args" 2>/dev/null; then
    echo "FAIL: the release version is not stamped into trivy"
    fail=1
fi
rm -f "$tmp/go.args"
g commit -q --allow-empty -m two
run && { echo "FAIL: a checkout that is not at a release tag is built"; fail=1; }
if [ -e "$tmp/go.args" ]; then
    echo "FAIL: go build ran without a release tag"
    fail=1
fi
[ "$fail" -eq 0 ] && echo PASS
exit "$fail"
