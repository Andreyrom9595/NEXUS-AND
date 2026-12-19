#!/bin/sh
set -eu
umask 077
case "${1:---check}" in --check) mode=check;; --install) mode=install;; *) exit 2;; esac
[ "$(id -u)" = 0 ]
. /etc/openwrt_release
[ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ] && [ "$DISTRIB_TARGET" = qualcommbe/ipq95xx ] && [ "${DISTRIB_BUILD:-}" = be7000-qwrt-beta5.4-mini ] && [ "${DISTRIB_REVISION:-}" = r0+4333-7b816228379 ] || { echo "Unsupported device or QWRT"; exit 1; }
for cfg in nexusand forkop; do test -s "/etc/config/$cfg"; done
apk info -v | grep -Fxq luci-app-nexusand-0.6.24 || { echo "Expected existing 0.6.24"; exit 1; }
apk info -v | grep -Fxq luci-i18n-nexusand-ru-0.6.24
test "$(df -k /overlay | awk 'END{print $4}')" -ge 10240
D=$(mktemp -d /tmp/nxbe.XXXXXX)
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

case "$DISTRIB_TARGET" in
 qualcommbe/ipq95xx)
 [ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ] && [ "${DISTRIB_BUILD:-}" = be7000-qwrt-beta5.4-mini ] || fail "Unsupported QWRT build"
 [ "$(field '@.be7000_compatible')" = true ] || fail "Release not approved for BE7000"
 for pkg in nexusand-0.0.0 forkop-2.0.0 sing-box-forkop-1.14.4-r1; do apk info -v | grep -Fxq "$pkg" || fail "Unsupported baseline: $pkg"; done ;;
 *) fail "Unsupported target";;
esac

[ "$(field '@.openwrt_series')" = "25.12" ] \
    || fail "Invalid OpenWrt series"

[ "$(field '@.target')" = "qualcommbe/ipq95xx" ] \
    || fail "Invalid manifest target"



[ "$(field '@.architecture')" = "aarch64" ] \
    || fail "Invalid manifest architecture"

[ "$(apk --print-arch)" = "aarch64" ] \
    || fail "Unsupported architecture"

[ "$(field '@.board')" = xiaomi,be7000 ] && [ "$(field '@.build')" = "$DISTRIB_BUILD" ] || fail "Wrong firmware"
[ "${DISTRIB_REVISION:-}" = r0+4333-7b816228379 ] && [ "$(field '@.revision')" = "$DISTRIB_REVISION" ] || fail "Unknown revision"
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
[ "$(jsonfilter -i "$DIR/manifest.json" -e '@.version')" = "$VERSION" ] || fail "Version mismatch"
"$ENGINE/metadata.sh" "$DIR" "$VERSION"

BE=0
if [ -f /etc/openwrt_release ]; then
 . /etc/openwrt_release
 [ "${DISTRIB_TARGET:-}" != qualcommbe/ipq95xx ] || BE=1
fi
CURRENT=$(apk info -v | sed -n 's/^luci-app-nexusand-//p' | head -n 1)
[ -n "$CURRENT" ] && [ "$(apk version -t "$VERSION" "$CURRENT")" = '>' ] || fail "Update must be newer"
OLDLANG=$(apk info -v | sed -n 's/^luci-i18n-nexusand-ru-//p' | head -n 1)
if [ -n "$OLDLANG" ]; then
 [ "$(apk version -t "$VERSION" "$OLDLANG")" = '>' ] || fail "Translation must be newer"
fi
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

if ! awk -v be="$BE" -v oldlang="$OLDLANG" '
/^\([0-9]+\/[0-9]+\)/ {
    count++

    if ($2 != "Upgrading" && !(be == 1 && oldlang == "" && $2 == "Installing" && $3 == "luci-i18n-nexusand-ru")) {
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
if [ "$BE" = 1 ]; then cp -p /etc/config/forkop "$STATE/forkop.before"; fi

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

if [ "$BE" = 1 ]; then cmp /etc/config/forkop "$STATE/forkop.before" || fail "Forkop configuration changed"; fi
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

set -- nexusand
if [ -f /etc/config/forkop ]; then set -- "$@" forkop; fi
tar -czf "$BACKUP.tmp" -C /etc/config "$@"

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
    stable) BRANCH=be7000-stable ;;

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

[ "$(field '@.board')" = xiaomi,be7000 ]
cat "$DIR/latest.json"

NXEND
chmod 700 ./*.sh
./channel.sh stable > latest.json
V="$(jsonfilter -i latest.json -e '@.version')"
printf '%s\n' "$V" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+
base=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/be7000-stable/packages
for f in manifest.json manifest.sig luci-app-nexusand-$V.apk luci-i18n-nexusand-ru-$V.apk; do
 wget -T 30 -O "$f" "$base/$V/$f"
done
test "$(jsonfilter -i manifest.json -e '@.version')" = "$V"
unset NX_WORKER
./install.sh "$D" "$V" check stable
[ "$mode" = install ] || exit 0
save=$(mktemp -d /root/nexus-be-backup.XXXXXX)
echo "Backup: $save"
sysupgrade -b "$save/config.tar.gz"
gzip -t "$save/config.tar.gz"
apk info -v > "$save/packages"
./install.sh "$D" "$V" install stable
rm -f /tmp/luci-indexcache*
/etc/init.d/rpcd reload
 || { echo "Invalid stable version"; exit 1; }
base=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/be7000-stable/packages
for f in manifest.json manifest.sig luci-app-nexusand-$V.apk luci-i18n-nexusand-ru-$V.apk; do
 wget -T 30 -O "$f" "$base/$V/$f"
done
test "$(jsonfilter -i manifest.json -e '@.version')" = "$V"
unset NX_WORKER
./install.sh "$D" "$V" check stable
[ "$mode" = install ] || exit 0
save=$(mktemp -d /root/nexus-be-backup.XXXXXX)
echo "Backup: $save"
sysupgrade -b "$save/config.tar.gz"
gzip -t "$save/config.tar.gz"
apk info -v > "$save/packages"
./install.sh "$D" "$V" install stable
rm -f /tmp/luci-indexcache*
/etc/init.d/rpcd reload
