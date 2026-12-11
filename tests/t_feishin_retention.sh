#!/bin/sh
# Feishin publish retention keeps the newest KEEP_BUILDS real build
# directories and deletes nothing else: runs the real Publish step in a
# throwaway container without network, as the non-root deploy user, ssh and
# rsync replaced by local stubs.
# Needs docker and the image $JGT_TEST_IMAGE (default ubuntu:24.04, never pulled).
# Usage: tests/t_feishin_retention.sh [<pipeline dir>]
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-$(dirname "$here")}
image=${JGT_TEST_IMAGE:-ubuntu:24.04}
user=jenkins-deploy
if ! command -v docker >/dev/null 2>&1 || ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "SKIP: needs docker and the image $image"
    exit 77
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/retention.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
python3 -I "$here/extract_sh_steps.py" block "$root/pipeline_feishin_build_deploy.groovy" Publish > "$tmp/block.sh" || exit 1
cp "$here/feishin_retention_case.sh" "$tmp/"
chmod -R a+rX "$tmp"
docker run --rm --network none -v "$tmp:/t:ro" "$image" sh /t/feishin_retention_case.sh /t/block.sh "$user"
