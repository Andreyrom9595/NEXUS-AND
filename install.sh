#!/bin/sh
set -eu
umask 077
case "${1:---check}" in --check) mode=check;; --install) mode=install;; *) exit 2;; esac
[ "$(id -u)" = 0 ]
. /etc/openwrt_release
[ "$(cat /tmp/sysinfo/board_name)" = cudy,wbr3000uax-v1-ubootmod ] && [ "$DISTRIB_TARGET" = mediatek/filogic ] && [ "$DISTRIB_ARCH" = aarch64_cortex-a53 ] && [ "$DISTRIB_RELEASE" = 25.12.4 ] || { echo "Unsupported Cudy"; exit 1; }
test -s /etc/config/nexusand
state=/tmp/nexusand-update-state
mkdir -m 700 "$state" 2>/dev/null || :
[ ! -L "$state" ] && [ "$(LC_ALL=C ls -ldn "$state" | awk '{print $1 ":" $3}')" = drwx------:0 ] || exit 1
exec 8>"$state/launch.lock"
flock -n 8 || exit 1
exec 9>"$state/worker.lock"
flock -n 9 || exit 1
apk info -v | grep -Fxq luci-app-nexusand-0.6.22 || { echo "Expected existing 0.6.22"; exit 1; }
apk info -v | grep -Fxq luci-i18n-nexusand-ru-0.6.22
test "$(df -k /overlay | awk 'END{print $4}')" -ge 10240
D=$(mktemp -d /tmp/nxcudy.XXXXXX)
trap 'rm -rf "$D"' EXIT
cd "$D"
cat > verify.sh <<'NXEND'
#!/bin/sh
set -eu

KEY="/usr/share/nexusand/update/release.pub"

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

[ "$#" -eq 2 ] || fail "Update directory required"

DIR="$1"

[ -f "$KEY" ] || fail "Public key missing"
[ -f "$DIR/manifest.json" ] || fail "Manifest missing"
[ -f "$DIR/manifest.sig" ] || fail "Signature missing"

usign -V \
    -m "$DIR/manifest.json" \
    -p "$KEY" \
    -x "$DIR/manifest.sig" \
    || fail "Invalid signature"

echo "SIGNATURE OK"

field() {
    jsonfilter -i "$DIR/manifest.json" -e "$1"
}

[ "$(field '@.schema')" = "1" ] \
    || fail "Unsupported manifest"

[ "$(field '@.project')" = "NEXUS-AND" ] \
    || fail "Invalid project"

CHANNEL="$2"

case "$CHANNEL" in
    stable) ;;
    *) fail "Unsupported channel" ;;
esac

[ "$(field "@.channel")" = "$CHANNEL" ] \
    || fail "Invalid channel"

VERSION="$(field '@.version')"

printf '%s\n' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' \
    || fail "Invalid version"

. /etc/openwrt_release

case "$DISTRIB_RELEASE" in
    25.12.4) ;;
    *) fail "Unsupported OpenWrt version" ;;
esac

[ "$(field '@.openwrt_series')" = "25.12" ] \
    || fail "Invalid OpenWrt series"

[ "$(field '@.target')" = "mediatek/filogic" ] \
    || fail "Invalid manifest target"

[ "$DISTRIB_TARGET" = "mediatek/filogic" ] \
    || fail "Unsupported target"

[ "$(field '@.architecture')" = "aarch64" ] \
    || fail "Invalid manifest architecture"

[ "$(apk --print-arch)" = "aarch64" ] \
    || fail "Unsupported architecture"

board=cudy,wbr3000uax-v1-ubootmod
[ "$(cat /tmp/sysinfo/board_name)" = "$board" ] && [ "$(field '@.board')" = "$board" ] || fail "Wrong board"
[ "$DISTRIB_ARCH" = aarch64_cortex-a53 ] || fail "Wrong architecture"
test -s /etc/config/nexusand || fail "Missing configuration"
installed=$(apk info -v)
for pkg in nexusand-0.0.0 sing-box-forkop-1.14.4-r1; do
 echo "$installed" | grep -Fxq "$pkg" || fail "Unsupported baseline"
done
echo "PLATFORM OK"

INDEX=0

for NAME in luci-app-nexusand luci-i18n-nexusand-ru
do
    FILE="$NAME-$VERSION.apk"

    [ "$(field "@.packages[$INDEX].name")" = "$NAME" ] \
        || fail "Invalid package name"

    [ "$(field "@.packages[$INDEX].file")" = "$FILE" ] \
        || fail "Invalid filename"

    [ "$(field "@.packages[$INDEX].version")" = "$VERSION" ] \
        || fail "Invalid package version"

    HASH="$(field "@.packages[$INDEX].sha256")"
    SIZE="$(field "@.packages[$INDEX].size")"

    printf '%s\n' "$HASH" | grep -Eq '^[a-f0-9]{64}$' \
        || fail "Invalid SHA256"

    [ -f "$DIR/$FILE" ] || fail "Package missing"

    [ "$(wc -c < "$DIR/$FILE" | tr -d ' ')" = "$SIZE" ] \
        || fail "Invalid package size"

    printf '%s  %s\n' "$HASH" "$DIR/$FILE" | sha256sum -c - \
        || fail "Checksum mismatch"

    INDEX=$((INDEX + 1))
done

[ -z "$(field '@.packages[2].name')" ] \
    || fail "Unexpected additional package"

echo "ALL PACKAGES VERIFIED"

NXEND
cat > metadata.sh <<'NXEND'
#!/bin/sh
set -eu
umask 077

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

[ "$#" -eq 2 ] || fail "Directory and version required"

DIR="$1"
VERSION="$2"

printf '%s\n' "$VERSION" |
    grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' ||
    fail "Invalid version"

META="$(mktemp /tmp/nexusand-meta.XXXXXX)"
trap 'rm -f "$META"' EXIT

for NAME in luci-app-nexusand luci-i18n-nexusand-ru
do
    FILE="$DIR/$NAME-$VERSION.apk"

    [ -f "$FILE" ] || fail "Package missing"

    apk adbdump --format json "$FILE" > "$META" ||
        fail "Cannot read APK metadata"

    field() {
        jsonfilter -i "$META" -e "$1"
    }

    [ "$(field '@.info.name')" = "$NAME" ] ||
        fail "APK name mismatch"

    [ "$(field '@.info.version')" = "$VERSION" ] ||
        fail "APK version mismatch"

    [ "$(field '@.info.arch')" = "noarch" ] ||
        fail "APK architecture mismatch"

    DEPS="$(field '@.info.depends[*]' | sort)"

    case "$NAME" in
        luci-app-nexusand)
            EXPECTED="$(printf '%s\n' libc luci-base nexusand usign | sort)"
            ;;
        luci-i18n-nexusand-ru)
            EXPECTED="$(printf '%s\n' libc luci-app-nexusand | sort)"
            ;;
    esac

    [ "$DEPS" = "$EXPECTED" ] ||
        fail "Unexpected package dependencies"

    echo "METADATA OK: $NAME $VERSION"
done

echo "ALL APK METADATA VERIFIED"

NXEND
cat > install.sh <<'NXEND'
#!/bin/sh
set -eu
umask 077
export LC_ALL=C

ENGINE="$PWD"

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

[ "$#" -eq 4 ] || fail "Directory, version and mode required"

DIR="$1"
VERSION="$2"
case "$VERSION" in ""|*[!0-9.]*) fail "Invalid version" ;; esac
MODE="$3"
CHANNEL="$4"

case "$MODE" in
    check|install) ;;
    *) fail "Invalid operation mode" ;;
esac

printf '%s\n' "$VERSION" |
    grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' ||
    fail "Invalid version"

APP="$DIR/luci-app-nexusand-$VERSION.apk"
LANG="$DIR/luci-i18n-nexusand-ru-$VERSION.apk"

echo "Verifying update..."

"$ENGINE/verify.sh" "$DIR" "$CHANNEL"
"$ENGINE/metadata.sh" "$DIR" "$VERSION"

[ "$(jsonfilter -i "$DIR/manifest.json" -e '@.version')" = "$VERSION" ] || fail "Version mismatch"
for n in luci-app-nexusand luci-i18n-nexusand-ru; do
 old=$(apk info -v | sed -n "s/^$n-//p")
 [ -n "$old" ] && [ "$(apk version -t "$VERSION" "$old")" = ">" ] || fail "Upgrade required"
done
echo "Checking APK transaction..."

PLAN="$(mktemp /tmp/nexusand-plan.XXXXXX)"
if [ "${NX_WORKER:-}" != 1 ]; then trap 'rm -f "$PLAN"' EXIT; fi

if ! apk add --simulate --verbose \
    --network=no \
    --allow-untrusted \
    "$APP" "$LANG" > "$PLAN" 2>&1
then
    cat "$PLAN"
    fail "APK simulation failed"
fi

cat "$PLAN"

echo "Checking transaction safety..."

if ! awk '
/^\(/ {
    if ($1 != "(" (count+1) "/2)") bad=1
    count++

    if ($2 != "Upgrading") {
        bad = 1
    }

    if ($3 == "luci-app-nexusand") {
        app++
    } else if ($3 == "luci-i18n-nexusand-ru") {
        lang++
    } else {
        bad = 1
    }
}
END {
    if (bad || count != 2 || app != 1 || lang != 1)
        exit 1
}
' "$PLAN"
then
    fail "Unsafe APK transaction"
fi

echo "TRANSACTION SAFETY OK"
echo "SIMULATION OK"
if [ "$MODE" = "check" ]; then
    echo "Test mode: no packages installed"
    if [ "${NX_WORKER:-}" = 1 ]; then return 0; fi
    exit 0
fi

PHASE=backup
echo "Creating configuration backup..."
"$ENGINE/backup.sh" || fail "Backup failed"

umask 077
STATE="$(mktemp -d /tmp/nexusand-install.XXXXXX)"
if [ "${NX_WORKER:-}" != 1 ]; then trap 'rm -f "$PLAN"; rm -rf "$STATE"' EXIT; fi

cp -p /etc/config/nexusand "$STATE/config.before"

apk info -v > "$STATE/packages.before.raw"
sort "$STATE/packages.before.raw" |
    grep -vE '^(luci-app-nexusand|luci-i18n-nexusand-ru)-' \
    > "$STATE/packages.before"

echo "Installation preparation OK"
echo "Installing NEXUS-AND packages..."

# Finish postchecks if the supervisor signals the shell during package replacement.
# Child commands retain their default signal dispositions.
if [ "${NX_WORKER:-}" = 1 ]; then
    trap 'echo "WARNING: stop requested during transaction, checking result"' HUP INT TERM
fi
PHASE=apk
apk add --network=no --allow-untrusted "$APP" "$LANG" ||
    fail "APK installation failed"

PHASE=postchecks
apk info -v > "$STATE/packages.after.raw"

sort "$STATE/packages.after.raw" |
    grep -vE "^(luci-app-nexusand|luci-i18n-nexusand-ru)-"     > "$STATE/packages.after"

cmp "$STATE/packages.before" "$STATE/packages.after" ||
    fail "Other packages changed"

cmp /etc/config/nexusand "$STATE/config.before" ||
    fail "Configuration changed"

grep -Fxq "luci-app-nexusand-$VERSION" "$STATE/packages.after.raw" ||
    fail "Application version mismatch"

grep -Fxq "luci-i18n-nexusand-ru-$VERSION" "$STATE/packages.after.raw" ||
    fail "Translation version mismatch"

echo "ALL OTHER PACKAGES UNCHANGED"
echo "CONFIG UNCHANGED"
echo "INSTALLED VERSION: $VERSION"
id=$(echo "$VERSION" | tr -d .)
view=/www/luci-static/resources/view/nexusand
test -s "$view/main_$id.js" && grep -Fq "view.nexusand.main_$id as main" "$view/nexusand_$id.js" && grep -Fq "nexusand/nexusand_$id" /usr/share/luci/menu.d/luci-app-nexusand.json || fail "LuCI assets mismatch"
echo "INSTALLATION SUCCESSFUL"

NXEND
cat > backup.sh <<'NXEND'
#!/bin/sh
set -eu
umask 077

BACKUP_DIR="/etc/nexusand-backup"

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$BACKUP_DIR/nexusand-$STAMP.tar.gz"

[ -f /etc/config/nexusand ] || {
    echo "ERROR: NEXUS-AND config not found"
    exit 1
}

tar -czf "$BACKUP.tmp" -C /etc/config nexusand

gzip -t "$BACKUP.tmp"
chmod 600 "$BACKUP.tmp"
mv "$BACKUP.tmp" "$BACKUP"

echo "BACKUP OK"
echo "$BACKUP"

NXEND
cat > channel.sh <<'NXEND'
#!/bin/sh
set -eu
umask 077

CHANNEL="${1:-stable}"
KEY="/usr/share/nexusand/update/release.pub"

case "$CHANNEL" in
    stable) BRANCH=cudy-stable ;;

    *) exit 1 ;;
esac

BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/$BRANCH/packages"
DIR="$(mktemp -d /tmp/nexusand-channel.XXXXXX)"
trap "rm -rf -- \"$DIR\"" EXIT

wget -T 15 -O "$DIR/latest.json" "$BASE/latest.json" >&2
wget -T 15 -O "$DIR/latest.sig" "$BASE/latest.sig" >&2

usign -V -m "$DIR/latest.json" -x "$DIR/latest.sig" -p "$KEY" >&2

field() {
    jsonfilter -i "$DIR/latest.json" -e "$1"
}

[ "$(field "@.schema")" = "1" ]
[ "$(field "@.project")" = "NEXUS-AND" ]
[ "$(field "@.channel")" = "$CHANNEL" ]

VERSION="$(field "@.version")"
case "$VERSION" in ""|*[!0-9.]*) exit 1 ;; esac
printf "%s\n" "$VERSION" | grep -Eq "^[0-9]+\.[0-9]+\.[0-9]+$"

[ "$(field '@.board')" = cudy,wbr3000uax-v1-ubootmod ]
cat "$DIR/latest.json"

NXEND
chmod 700 ./*.sh
./channel.sh stable > latest.json
V=6.26.0
test "$(jsonfilter -i latest.json -e '@.version')" = "$V"
base=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/cudy-stable/packages
for f in manifest.json manifest.sig luci-app-nexusand-$V.apk luci-i18n-nexusand-ru-$V.apk; do
 wget -T 30 -O "$f" "$base/$V/$f"
done
test "$(jsonfilter -i manifest.json -e '@.version')" = "$V"
unset NX_WORKER
./install.sh "$D" "$V" check stable
[ "$mode" = install ] || exit 0
save=$(mktemp -d /root/nexus-cudy-backup.XXXXXX)
echo "Backup: $save"
sysupgrade -b "$save/config.tar.gz"
gzip -t "$save/config.tar.gz"
apk info -v > "$save/packages"
./install.sh "$D" "$V" install stable
rm -f /tmp/luci-indexcache*
exec 8>&- 9>&-
/etc/init.d/rpcd reload
echo "Cudy 6.26.0 installed"
