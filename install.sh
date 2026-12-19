#!/bin/sh
set -eu

VERSION="0.6.22"
BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/b78feff/packages"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

echo "================================"
echo " NEXUS-AND $VERSION Stable"
echo "================================"

MODE="${1:---install}"

case "$MODE" in
    --install|--check) ;;
    *) die "Invalid mode" ;;
esac

[ "$(id -u)" = "0" ] || die "Root required"

. /etc/openwrt_release

case "$DISTRIB_RELEASE" in
    25.12.*) ;;
    *) die "Unsupported OpenWrt version" ;;
esac

[ "$DISTRIB_TARGET" = "mediatek/filogic" ] ||
    die "Unsupported target"

[ "$DISTRIB_ARCH" = "aarch64_cortex-a53" ] ||
    die "Unsupported architecture"

for PKG in forkop luci-app-forkop podkop luci-app-podkop; do
    if apk info -e "$PKG" >/dev/null 2>&1; then
        die "$PKG detected. Existing installation preserved."
    fi
done

for SERVICE in forkop podkop; do
    [ ! -e "/etc/init.d/$SERVICE" ] ||
        die "$SERVICE service detected"
done

WORK="$(mktemp -d /tmp/nexusand.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

APP="luci-app-nexusand-$VERSION.apk"
LANG="luci-i18n-nexusand-ru-$VERSION.apk"
CORE="nexusand-0.0.0.apk"
SING="sing-box-forkop_1.14.4-r1_base_aarch64_cortex-a53.apk"

echo "[1/5] Downloading packages"

wget -O "$APP" "$BASE/$VERSION/$APP"
wget -O "$LANG" "$BASE/$VERSION/$LANG"

echo "[2/5] Verifying SHA256"

cat <<'SUMS' | sha256sum -c
85ca48a274b5d8ed9311aecec84da4691dcb0c2637a1a0d13bfd51c243fec7d1  luci-app-nexusand-0.6.22.apk
02cf719390700082e098117f49e68211144eea946b125f70fe85e4c26a5fc074  luci-i18n-nexusand-ru-0.6.22.apk
SUMS

set -- "./$APP" "./$LANG"

if apk info -e nexusand >/dev/null 2>&1; then
    apk info -v | grep -Fxq 'nexusand-0.0.0' ||
        die "Unsupported existing nexusand core"
else
    wget -O "$CORE" "$BASE/0.4.9/$CORE"
    printf '%s  %s\n' \
        '3254e6d4ec11e07956546cfa39067ab7abee7cd7eb71ca1b47abbf28491b8fc8' \
        "$CORE" | sha256sum -c -
    set -- "./$CORE" "$@"
fi

if apk info -e sing-box-forkop >/dev/null 2>&1; then
    sing-box version | grep -q '^sing-box version 1\.14\.4-r1$' ||
        die "Unsupported existing sing-box"
    echo "Existing sing-box preserved"
else
    wget -O "$SING" "$BASE/0.4.9/$SING"
    printf '%s  %s\n' \
        '1c215f169a495e158491b8ff3416bc62c86dae809a9d377c720f0293ef3e674d' \
        "$SING" | sha256sum -c -
    set -- "./$SING" "$@"
fi

echo "[3/5] Checking dependencies"

apk update

apk add --simulate --verbose --allow-untrusted "$@" \
    > "$WORK/plan" 2>&1 || {
    cat "$WORK/plan"
    die "Simulation failed"
}

cat "$WORK/plan"

awk '
/^\([0-9]+\/[0-9]+\)/ {
    if ($2 == "Installing") next
    if ($2 ~ /^(Upgrading|Downgrading|Reinstalling)$/ &&
        $3 ~ /^(luci-app-nexusand|luci-i18n-nexusand-ru)$/) next
    bad=1
}
END {exit bad}
' "$WORK/plan" || die "Unsafe package transaction"

if [ "$MODE" = "--check" ]; then
    echo "SIMULATION OK - nothing installed"
    exit 0
fi

if [ -f /etc/config/nexusand ]; then
    mkdir -p /root/nexusand-backup
    chmod 700 /root/nexusand-backup
    BACKUP="/root/nexusand-backup/nexusand-$(date +%Y%m%d-%H%M%S)"
    cp -p /etc/config/nexusand "$BACKUP"
    echo "Configuration backup: $BACKUP"
fi

echo "[4/5] Installing NEXUS-AND"

apk add --verbose --allow-untrusted "$@"

for PKG in luci-app-nexusand luci-i18n-nexusand-ru; do
    apk info -v | grep -Fxq "$PKG-$VERSION" ||
        die "Version mismatch: $PKG"
done

if [ -n "${BACKUP:-}" ]; then
    cmp /etc/config/nexusand "$BACKUP" ||
        die "Configuration changed. Backup: $BACKUP"
fi

echo "[5/5] Checking LuCI"

VIEW="/www/luci-static/resources/view/nexusand"

test -s "$VIEW/main_0622.js" || die "Missing main JS"
test -s "$VIEW/nexusand_0622.js" || die "Missing entry JS"
test -s "$VIEW/converter.html" || die "Missing converter"

grep -Fq 'view.nexusand.main_0622' \
    "$VIEW/nexusand_0622.js" ||
    die "Invalid JS reference"

grep -Fq 'nexusand/nexusand_0622' \
    /usr/share/luci/menu.d/luci-app-nexusand.json ||
    die "Invalid menu path"

rm -f /tmp/luci-indexcache*
rm -rf /tmp/luci-modulecache

/etc/init.d/rpcd restart
/etc/init.d/uhttpd restart

echo "================================"
echo " NEXUS-AND $VERSION installed"
echo " Open LuCI in your browser"
echo "================================"
