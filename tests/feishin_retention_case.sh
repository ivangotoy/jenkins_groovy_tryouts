#!/bin/sh
# Runs inside a throwaway container as root (see t_feishin_retention.sh):
# builds a fake PUBLISH_DIR with six builds, hostile names and a symlink, runs
# the Publish step as <user> with ssh and rsync replaced by local stubs.
# Usage: feishin_retention_case.sh <publish step> [<user>]
set -u
BLOCK=$1
user=${2:-root}
id http >/dev/null 2>&1 || useradd -M http
[ "$user" = root ] || id "$user" >/dev/null 2>&1 || useradd -M "$user"
rm -rf /srv/pub /srv/sim /work
mkdir -p /srv/pub /srv/sim/victim /srv/sim/victim2 /srv/sim/victim3 /work/feishin/dist
for v in victim victim2 victim3; do echo keep > "/srv/sim/$v/marker"; done
: > /work/feishin/dist/Feishin-linux-x64.tar.xz
: > /work/feishin/dist/Feishin-1.0.0-win-x64.exe
i=1
for d in 20260101-000000 20260102-000000 20260103-000000 20260104-000000 20260105-000000 20260106-000000; do
    mkdir "/srv/pub/feishin-$d"
    touch -d "2026-01-0$i 00:00" "/srv/pub/feishin-$d"
    i=$((i + 1))
done
# names another user of PUBLISH_DIR could plant, older than every build so
# that retention reaches them: blanks, a newline, a symlink
mkdir "/srv/pub/feishin-x victim"
touch -d 2025-01-01 "/srv/pub/feishin-x victim"
mkdir "/srv/pub/feishin-y
victim2"
touch -d 2025-01-01 "/srv/pub/feishin-y
victim2"
ln -s /srv/sim/victim3 /srv/pub/feishin-20250101-000000
if [ "$user" = root ]; then
    chown -R http: /srv/pub
else
    chown -R "$user": /srv/pub /srv/sim /work/feishin
fi
cat > /work/run.sh <<'EOF'
export PUBLISH_HOST=deploy@publish.example.invalid PUBLISH_DIR=/srv/pub KEEP_BUILDS=5
ssh() { shift; (cd /srv/sim && sh -c "$*"); }
rsync() {
    dest=
    for a; do dest=$a; done
    dest=${dest#*:}
    n=$#
    k=0
    for a; do k=$((k + 1)); [ "$k" -lt "$n" ] && cp "$a" "$dest"; done
}
cd /work/feishin || exit 1
. "$1"
EOF
if [ "$user" = root ]; then
    sh /work/run.sh "$BLOCK"
else
    su "$user" -s /bin/sh -c "sh /work/run.sh $BLOCK"
fi
rc=$?
fail=0
[ "$rc" -eq 0 ] || { echo "FAIL: publish step failed (rc $rc)"; fail=1; }
for v in victim victim2 victim3; do
    [ -f "/srv/sim/$v/marker" ] || { echo "FAIL: /srv/sim/$v deleted by retention"; fail=1; }
done
# the planted names are not builds: retention leaves them, the symlink too
[ -L /srv/pub/feishin-20250101-000000 ] || { echo "FAIL: symlink feishin-20250101-000000 removed"; fail=1; }
[ -d "/srv/pub/feishin-x victim" ] || { echo "FAIL: feishin-x victim removed"; fail=1; }
[ -d "/srv/pub/feishin-y
victim2" ] || { echo "FAIL: feishin-y<newline>victim2 removed"; fail=1; }
builds=$(find /srv/pub -mindepth 1 -maxdepth 1 -type d -name 'feishin-*' | grep -cxE '/srv/pub/feishin-[0-9]{8}-[0-9]{6}')
[ "$builds" -eq 5 ] || { echo "FAIL: $builds builds kept, want 5"; fail=1; }
for old in 20260101-000000 20260102-000000; do
    [ -d "/srv/pub/feishin-$old" ] && { echo "FAIL: oldest build feishin-$old not removed"; fail=1; }
done
find /srv/pub -mindepth 1 -maxdepth 1 -name '.partial-*' | grep -q . && { echo "FAIL: staging directory left"; fail=1; }
[ "$fail" -eq 0 ] && echo PASS
exit "$fail"
