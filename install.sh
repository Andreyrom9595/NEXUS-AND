#!/bin/sh
# NEXUS-AND signed stable bootstrap v1
set -eu
export LC_ALL=C
umask 077
die() { echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "Run as root"
for x in apk wget usign sha256sum jsonfilter; do command -v "$x" >/dev/null || die "Missing $x"; done
. /etc/openwrt_release
BE=0
case "$DISTRIB_TARGET" in
 mediatek/filogic) case "$DISTRIB_RELEASE" in 25.12.*) ;; *) die "OpenWrt 25.12 required";; esac;;
 qualcommbe/ipq95xx) BE=1; [ "${DISTRIB_BUILD:-}" = be7000-qwrt-beta5.4-mini ] && [ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ] || die "Unsupported QWRT"; for pkg in nexusand-0.0.0 forkop-2.0.0 sing-box-forkop-1.14.4-r1; do apk info -v | grep -Fxq "$pkg" || die "Unsupported baseline"; done;;
 *) die "Unsupported platform";;
esac
[ "$(apk --print-arch)" = aarch64 ] || die "Unsupported architecture"
NX="$(mktemp -d /tmp/nexusand-stable.XXXXXX)"
trap 'rm -rf "$NX"' EXIT
base=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/main/packages
cat > "$NX/release.pub" <<'KEY'
untrusted comment: NEXUS-AND Release Signing Key
RWQMDCZoE+Z+Qq0TsGvGMSSssbINDXPz+h3sQlFkmmcByWCFzHvCNvOI
KEY
get() { wget -T 30 -O "$NX/$2" "$base/$1" || die "Download failed $1"; }
field() { jsonfilter -i "$NX/$1.json" -e "@.$2"; }
signed() {
 get "$1$2.json" "$2.json"
 get "$1$2.sig" "$2.sig"
 usign -V -m "$NX/$2.json" -x "$NX/$2.sig" -p "$NX/release.pub" || die "Signature failed"
 [ "$(field "$2" schema)" = 1 ] && [ "$(field "$2" project)" = NEXUS-AND ] && [ "$(field "$2" channel)" = stable ] || die "Invalid stable metadata"
}
signed '' latest
V="$(field latest version)"
case "$V" in ""|*[!0-9.]*) die "Invalid version";; esac
printf '%s\n' "$V" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || die "Invalid version"
[ "$(apk version -t "$V" 0.6.20)" != '<' ] || die "Stable too old"
signed "$V/" manifest
[ "$(field manifest version)" = "$V" ] && [ "$(field manifest architecture)" = aarch64 ] && [ "$(field manifest target)" = mediatek/filogic ] && [ "$(field manifest openwrt_series)" = 25.12 ] || die "Manifest mismatch"
[ "$BE" = 0 ] || [ "$(field manifest be7000_compatible)" = true ] || die "BE7000 not approved"
[ -z "$(field manifest packages[2].name)" ] || die "Extra package"
i=0
apk info -v > "$NX/before"
for n in luci-app-nexusand luci-i18n-nexusand-ru; do
 f="$n-$V.apk"
 k="packages[$i]"
 [ "$(field manifest "$k.name")" = "$n" ] && [ "$(field manifest "$k.version")" = "$V" ] && [ "$(field manifest "$k.file")" = "$f" ] || die "Unexpected package"
 hash="$(field manifest "$k.sha256")"
 case "$hash" in *[!0-9a-f]*) die "Invalid checksum";; esac
 [ "${#hash}" = 64 ] || die "Invalid checksum"
 old="$(sed -n "s/^$n-\\([0-9].*\\)$/\\1/p" "$NX/before" | head -1)"
 if [ -n "$old" ]; then
  case "$(apk version -t "$V" "$old")" in '>'|'=') ;; *) die "Refusing downgrade of $n";; esac
 fi
 get "$V/$f" "$f"
 [ "$(wc -c < "$NX/$f" | tr -d ' ')" = "$(field manifest "$k.size")" ] || die "Size mismatch"
 printf '%s  %s\n' "$hash" "$NX/$f" | sha256sum -c - || die "Checksum mismatch"
 i=$((i+1))
done
(
set -- "$NX" "$V"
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

)
APP="$NX/luci-app-nexusand-$V.apk"
LANGFILE="$NX/luci-i18n-nexusand-ru-$V.apk"
echo "Verified stable $V"
if [ -f /etc/config/nexusand ]; then
 mkdir -p /etc/nexusand-backup
 chmod 700 /etc/nexusand-backup
 save="/etc/nexusand-backup/nexusand-$(date +%Y%m%d-%H%M%S).tar.gz"
 [ ! -e "$save" ] || die "Backup already exists"
 tar -czf "$save" -C /etc/config nexusand
 gzip -t "$save"
 cp -p /etc/config/nexusand "$NX/config"
 echo "Backup: $save"
fi
if [ "$BE" = 1 ]; then
 [ -f /etc/config/nexusand ] && [ -f /etc/config/forkop ] || die "Missing configuration"
 cp -p /etc/config/forkop "$NX/forkop"
 apk add --simulate --verbose --network=no --allow-untrusted "$APP" "$LANGFILE" > "$NX/plan" 2>&1 || { cat "$NX/plan"; die "Simulation failed"; }
 cat "$NX/plan"
 awk '/^\([0-9]+\/[0-9]+\)/ {if ($2 !~ /^(Installing|Upgrading|Reinstalling)$/ || $3 !~ /^(luci-app-nexusand|luci-i18n-nexusand-ru)$/) bad=1} END {exit bad}' "$NX/plan" || die "Unsafe transaction"
 case "${1:-}" in --install) ;; ''|--check) echo "SIMULATION OK"; exit 0;; *) die "Invalid mode";; esac
 apk add --network=no --allow-untrusted "$APP" "$LANGFILE"
 apk info -v > "$NX/after"
 for f in before after; do sort "$NX/$f" | grep -vE '^(luci-app-nexusand|luci-i18n-nexusand-ru)-' > "$NX/$f.other"; done
 cmp "$NX/before.other" "$NX/after.other" || die "Other packages changed"
 cmp /etc/config/forkop "$NX/forkop" || die "Forkop configuration changed"
elif apk info -e nexusand >/dev/null 2>&1 && apk info -e sing-box-forkop >/dev/null 2>&1 && sing-box version | grep -q '^sing-box version 1\.14\.4-r1$' && [ ! -e /etc/init.d/forkop ] && ! apk info -e forkop >/dev/null 2>&1; then
 apk add --simulate --verbose --network=no --allow-untrusted "$APP" "$LANGFILE" > "$NX/plan" 2>&1 || { cat "$NX/plan"; die "Simulation failed"; }
 cat "$NX/plan"
 awk '/^\([0-9]+\/[0-9]+\)/ {if ($2 !~ /^(Installing|Upgrading|Reinstalling)$/ || $3 !~ /^(luci-app-nexusand|luci-i18n-nexusand-ru)$/) exit 1}' "$NX/plan" || die "Unexpected APK transaction"
 apk add --network=no --allow-untrusted "$APP" "$LANGFILE"
else
(
readonly NX_STABLE_APP="$APP" NX_STABLE_LANG="$LANGFILE"
#!/bin/sh
set -eu

VERSION="0.5.0"
BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/main/packages/${VERSION}"
CORE="sing-box-forkop_1.14.4-r1_base_aarch64_cortex-a53.apk"
CORE_URL="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/main/packages/${VERSION}"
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
    apk add --simulate --allow-untrusted ./nexusand-0.0.0.apk "./$CORE" "$NX_STABLE_APP" "$NX_STABLE_LANG"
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
apk add --simulate --allow-untrusted ./nexusand-0.0.0.apk "$NX_STABLE_APP" "$NX_STABLE_LANG"
apk add --allow-untrusted ./nexusand-0.0.0.apk "$NX_STABLE_APP" "$NX_STABLE_LANG"
apk info -e nexusand >/dev/null
)
fi
apk info -v > "$NX/after"
for n in luci-app-nexusand luci-i18n-nexusand-ru; do grep -Fxq "$n-$V" "$NX/after" || die "Version mismatch $n"; done
[ ! -f "$NX/config" ] || cmp /etc/config/nexusand "$NX/config" || die "Configuration changed. Backup: $save"
view=/www/luci-static/resources/view/nexusand
test -s "$view/converter.html" && test -s "$view/main_$(echo "$V" | tr -d .).js" || die "Check LuCI assets"
rm -f /tmp/luci-indexcache*
rm -rf /tmp/luci-modulecache
/etc/init.d/rpcd restart
if [ -x /etc/init.d/uhttpd ]; then /etc/init.d/uhttpd restart; fi
for obj in nexusand.access nexusand.update; do
 count=0
 until ubus list | grep -Fxq "$obj"; do
  count=$((count+1))
  [ "$count" -lt 10 ] || die "Installed but RPC unavailable: $obj"
  sleep 1
 done
done
echo "NEXUS-AND Stable $V OK"
