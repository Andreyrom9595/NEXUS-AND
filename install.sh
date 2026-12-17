#!/bin/sh
set -eu

VERSION="0.5.0"
BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/main/packages/${VERSION}"
CORE="sing-box-forkop_1.14.4-r1_base_aarch64_cortex-a53.apk"
CORE_URL="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/main/packages/${VERSION}"
CORE_SHA="1c215f169a495e158491b8ff3416bc62c86dae809a9d377c720f0293ef3e674d"

echo "================================"
echo " NEXUS-AND ${VERSION} Installer"
echo "================================"

[ "$(id -u)" = "0" ] || exit 1

if [ ! -f /etc/openwrt_release ]; then
    echo "ERROR: OpenWrt required"
    exit 1
fi

. /etc/openwrt_release

if [ "${DISTRIB_RELEASE%.*}" != "25.12" ] ||
   [ "$DISTRIB_ARCH" != "aarch64_cortex-a53" ] ||
   [ "$DISTRIB_TARGET" != "mediatek/filogic" ]; then
    echo "ERROR: Unsupported OpenWrt platform"
    exit 1
fi

command -v apk >/dev/null


WORK="$(mktemp -d /tmp/nexusand.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

echo "[1/5] Downloading packages..."

wget -O nexusand-0.0.0.apk \
    "$BASE/nexusand-0.0.0.apk"

wget -O luci-app-nexusand-0.5.0.apk \
    "$BASE/luci-app-nexusand-0.5.0.apk"

wget -O luci-i18n-nexusand-ru-0.5.0.apk "$BASE/luci-i18n-nexusand-ru-0.5.0.apk"
wget -O SHA256SUMS.txt "$BASE/SHA256SUMS.txt"

echo "[2/5] Verifying packages..."

wget -O "$CORE" "$CORE_URL/$CORE"
sha256sum -c SHA256SUMS.txt

if apk info -e forkop >/dev/null 2>&1 || apk info -e luci-app-forkop >/dev/null 2>&1; then
    echo "Original Forkop detected."
    BACKUP="/root/forkop-backup-$(date +%Y%m%d-%H%M%S).tar.gz"
    sysupgrade -b "$BACKUP"
    test -s "$BACKUP"
    gzip -t "$BACKUP"
    echo "Backup saved: $BACKUP"
    echo "Replace Forkop with NEXUS-AND? [y/N]"
    read -r ANSWER
    case "$ANSWER" in
        y|Y|yes|YES) ;;
        *) echo "Installation cancelled."; exit 1 ;;
    esac
    apk update
    apk add --simulate --allow-untrusted ./*.apk
    if [ -x /etc/init.d/forkop ]; then
        /etc/init.d/forkop stop
        /etc/init.d/forkop disable
    fi
    for PKG in luci-i18n-forkop-ru luci-app-forkop forkop; do
        if apk info -e "$PKG" >/dev/null 2>&1; then
            apk del "$PKG"
        fi
    done
    echo "Original Forkop removed."
fi

echo "[3/5] Checking sing-box..."

if ! apk info -e sing-box-forkop >/dev/null 2>&1 ||
   ! sing-box version | grep -q '^sing-box version 1\.14\.4-r1$'; then

    printf '%s  %s\n' "$CORE_SHA" "$CORE" | sha256sum -c -

    apk update
    apk add --allow-untrusted "./$CORE"
else
    apk update
fi

echo "[4/5] Installing NEXUS-AND..."

apk add --allow-untrusted \
    ./nexusand-0.0.0.apk \
    ./luci-app-nexusand-0.5.0.apk \
    ./luci-i18n-nexusand-ru-0.5.0.apk

apk info -e nexusand >/dev/null
apk info -e luci-app-nexusand >/dev/null
apk info -e luci-i18n-nexusand-ru >/dev/null

echo "[5/5] Refreshing LuCI..."

rm -f /tmp/luci-indexcache*
rm -rf /tmp/luci-modulecache

if [ -x /etc/init.d/uhttpd ]; then
    /etc/init.d/uhttpd restart
fi

echo "================================"
echo " NEXUS-AND installed successfully"
echo " Version: ${VERSION}"
echo "================================"
