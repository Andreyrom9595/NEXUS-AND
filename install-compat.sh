#!/bin/sh
set -eu

VERSION="0.5.1"
BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/compat-test/packages/${VERSION}"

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

COMPAT=0
if apk info -e forkop >/dev/null 2>&1 || apk info -e luci-app-forkop >/dev/null 2>&1 || [ -e /etc/init.d/forkop ]; then
    COMPAT=1
    echo "Forkop detected: compatibility mode"
    if ! apk info -e sing-box-forkop >/dev/null 2>&1; then
        echo "ERROR: Existing sing-box-forkop package required"
        exit 1
    fi
fi

[ -e /etc/init.d/forkop ] || { echo "ERROR: Forkop required"; exit 1; }
[ "$COMPAT" = 1 ] || exit 1

WORK="$(mktemp -d /tmp/nexusand.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

echo "[1/5] Downloading packages..."

wget -O nexusand-0.5.1.apk \
    "$BASE/nexusand-0.5.1.apk"

wget -O luci-app-nexusand-0.5.1.apk \
    "$BASE/luci-app-nexusand-0.5.1.apk"

wget -O luci-i18n-nexusand-ru-0.5.1.apk "$BASE/luci-i18n-nexusand-ru-0.5.1.apk"
wget -O SHA256SUMS.txt "$BASE/SHA256SUMS.txt"

echo "[2/5] Verifying packages..."

sha256sum -c SHA256SUMS.txt

echo "[3/5] Checking sing-box..."

echo "Preserving existing Forkop core"
CORE_INSTALLED=$(apk info -v sing-box-forkop | grep "^sing-box-forkop-" | head -n 1)
[ -n "$CORE_INSTALLED" ] || exit 1
CORE_VERSION=${CORE_INSTALLED#sing-box-forkop-}

echo "[4/5] Installing NEXUS-AND..."

apk add --simulate --allow-untrusted "sing-box-forkop=$CORE_VERSION" \
    ./nexusand-0.5.1.apk \
    ./luci-app-nexusand-0.5.1.apk \
    ./luci-i18n-nexusand-ru-0.5.1.apk

echo "Simulation completed. No packages installed."
