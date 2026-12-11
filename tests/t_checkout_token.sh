#!/bin/sh
# The docker_images Checkout step sends the token to SOURCE_REPO but never to
# the target of a redirect: runs the real step against local Git HTTP stubs
# (A on 18081 redirects to B on localhost:18082; C on 18083 serves directly).
# Needs git, python3 and the local ports 18081-18083.
# Usage: tests/t_checkout_token.sh [<pipeline dir>]
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-$(dirname "$here")}
if ! command -v git >/dev/null 2>&1; then
    echo "SKIP: needs git"
    exit 77
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/token.XXXXXX") || exit 1
pids=
trap 'kill $pids 2>/dev/null; rm -rf "$tmp"' EXIT
python3 -I "$here/extract_sh_steps.py" block "$root/pipeline_docker_images_deploy.groovy" Checkout > "$tmp/block.sh" || exit 1
stub="$here/git_http_stub.py"
python3 -I "$stub" 18082 - > "$tmp/b.log" 2>&1 & pids="$pids $!"
python3 -I "$stub" 18081 http://localhost:18082 > "$tmp/a.log" 2>&1 & pids="$pids $!"
python3 -I "$stub" 18083 - > "$tmp/c.log" 2>&1 & pids="$pids $!"
# Every stub has to serve (A redirecting to a live B), or the redirect case
# passes without a redirect ever being offered.
i=0
until python3 -I -c 'import sys, urllib.request as u
for p in sys.argv[1:]:
    u.urlopen("http://127.0.0.1:%s/repo.git/HEAD" % p, timeout=2).read()' 18081 18083 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -ge 50 ]; then
        echo "FAIL: the Git HTTP stubs are not serving"
        exit 1
    fi
    sleep 0.1
done
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0
export GIT_TOKEN=test-token-not-real
fail=0
mkdir "$tmp/redirect" "$tmp/direct"
(cd "$tmp/redirect" && SOURCE_REPO=http://127.0.0.1:18081/repo.git sh "$tmp/block.sh") > "$tmp/redirect.log" 2>&1
if grep -q 'Authorization: yes' "$tmp/b.log"; then
    echo "FAIL: the token reached the redirect target"
    fail=1
fi
(cd "$tmp/direct" && SOURCE_REPO=http://127.0.0.1:18083/repo.git sh "$tmp/block.sh") > "$tmp/direct.log" 2>&1
if ! grep -q 'info/refs Authorization: yes' "$tmp/c.log"; then
    echo "FAIL: the token did not reach SOURCE_REPO"
    fail=1
fi
[ "$fail" -eq 0 ] && echo PASS
exit "$fail"
