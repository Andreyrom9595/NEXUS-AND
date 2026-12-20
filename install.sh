#!/bin/sh

apk_update_retry() {
    attempt=1
    while [ "$attempt" -le 3 ]; do
        echo "Updating repositories: $attempt/3"
        if apk update; then
            return 0
        fi
        [ "$attempt" -lt 3 ] || break
        sleep 5
        attempt=$((attempt + 1))
    done
    fail "Repository update failed after 3 attempts"
}

set -eu
umask 077
export LC_ALL=C
fail(){ echo "ERROR: $*" >&2; exit 1; }
case "${1:---check}" in --check) mode=check;; --install) mode=install;; *) fail "Use --check or --install";; esac
[ "$(id -u)" = 0 ]
. /etc/openwrt_release
[ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ] && [ "$DISTRIB_TARGET" = qualcommbe/ipq95xx ] && [ "$(apk --print-arch)" = aarch64 ] || fail "Unsupported Xiaomi target"
case "${DISTRIB_BUILD:-}/${DISTRIB_REVISION:-}" in
 be7000-qwrt-beta5.4-mini/r0+4333-7b816228379) FORKVER=2.0.0;;
 be7000-qwrt-beta5.5.1-mini/r0+4333-7b816228379) FORKVER=2.0.0-r1;;
 *) fail "Unsupported QWRT build or revision";;
esac
export FORKVER
for tool in usign jsonfilter wget sha256sum flock sysupgrade; do command -v "$tool" >/dev/null || fail "Missing $tool"; done
state=/tmp/nexusand-update-state
mkdir -m 700 "$state" 2>/dev/null || :
[ ! -L "$state" ] && [ "$(LC_ALL=C ls -ldn "$state" | awk '{print $1 ":" $3}')" = drwx------:0 ] || exit 1
exec 8>"$state/launch.lock"
flock -n 8 || exit 1
exec 9>"$state/worker.lock"
flock -n 9 || exit 1
D=$(mktemp -d /tmp/nxbe.XXXXXX)
trap 'rm -rf "$D"' EXIT
cd "$D"
apk info -v > before
test -s before
grep -Fxq sing-box-forkop-1.14.4-r1 before || fail "Unsupported sing-box baseline"
needfork=0
if grep -q '^forkop-[0-9]' before; then
 grep -Fxq "forkop-$FORKVER" before || fail "Incompatible Forkop"
 test -s /etc/config/forkop || fail "Missing Forkop configuration"
else
 needfork=1
fi
export needfork
if grep -q '^nexusand-[0-9]' before; then
 grep -Fxq nexusand-0.0.0 before && test -s /etc/config/nexusand || fail "Incompatible NEXUS-AND backend"
fi
if grep -Eq '^(podkop|luci-app-podkop|sing-box)-[0-9]' before || [ -e /etc/init.d/podkop ]; then fail "Conflicting VPN software"; fi
current=$(sed -n 's/^luci-app-nexusand-//p' before)
lang=$(sed -n 's/^luci-i18n-nexusand-ru-//p' before)
[ "$current" = "$lang" ] || fail "Mixed LuCI versions"
[ "$needfork" = 0 ] || [ -z "$current" ] || fail "Installed LuCI requires Forkop"
test "$(df -k /overlay | awk 'END{print $4}')" -ge 10240
backup(){
 save=$(mktemp -d /root/nexus-be-backup.XXXXXX)
 echo "Backup: $save"
 sysupgrade -b "$save/config.tar.gz"
 gzip -t "$save/config.tar.gz"
 cp before "$save/packages"
}
cat > release.pub <<'NXKEY'
untrusted comment: NEXUS-AND Release Signing Key
RWQMDCZoE+Z+Qq0TsGvGMSSssbINDXPz+h3sQlFkmmcByWCFzHvCNvOI
NXKEY
[ ! -e /usr/share/nexusand/update/release.pub ] || cmp release.pub /usr/share/nexusand/update/release.pub || fail "Different installed key"
cat > verify.sh <<'NXEND'
#!/bin/sh
set -eu

KEY="$PWD/release.pub"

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

[ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ] && [ "$DISTRIB_TARGET" = qualcommbe/ipq95xx ] || fail "Wrong target"
[ "$(field '@.board')" = xiaomi,be7000 ] && [ "$(field '@.target')" = "$DISTRIB_TARGET" ] || fail "Wrong manifest target"
[ "$(field '@.architecture')" = aarch64 ] && [ "$(apk --print-arch)" = aarch64 ] || fail "Unsupported architecture"
[ "$(field '@.be7000_compatible')" = true ] || fail "Not approved for Xiaomi"
[ "$(field '@.revision')" = "$DISTRIB_REVISION" ] || fail "Wrong revision"
if [ "$(field '@.build')" != "$DISTRIB_BUILD" ]; then
 field '@.compatible_builds[*]' | grep -Fxq "$DISTRIB_BUILD" || fail "Wrong firmware"
fi
series=$(field '@.openwrt_series')
case "$DISTRIB_BUILD/$DISTRIB_REVISION" in
 be7000-qwrt-beta5.4-mini/r0+4333-7b816228379|be7000-qwrt-beta5.5.1-mini/r0+4333-7b816228379) [ "$series" = 25.12 ] || fail "Wrong QWRT series";;
 *) echo "$series" | grep -Eq '^[0-9]+[.][0-9]+$' || fail "Invalid series"
    case "${DISTRIB_RELEASE:-}" in "$series".*) ;; *) fail "Unknown QWRT series";; esac;;
esac
grep -Fxq sing-box-forkop-1.14.4-r1 before || fail "Unsupported baseline"
if [ "$needfork" = 0 ]; then grep -Fxq "forkop-$FORKVER" before || fail "Unsupported Forkop"; fi
if grep -q '^luci-app-nexusand-' before; then
 grep -Fxq nexusand-0.0.0 before && test -s /etc/config/nexusand || fail "Backend missing"
fi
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
/^ *[(]/ {
    if ($0 !~ /^\([0-9]+\/[0-9]+\)/) bad=1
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
cat > fetch.sh <<'NXEND'
nx_get() (
    dest=$1
    url=$2
    limit=$3
    case "$url" in https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/*) ;; *) exit 44;; esac
    part="$dest.part"
    trap 'rm -f "$part"' EXIT
    if wget -T "$limit" -O "$part" "$url" >&2 && test -s "$part"; then
        mv "$part" "$dest" || exit 42
        exit 0
    fi
    if ! command -v curl >/dev/null; then
        echo 'Ошибка wget. Для резервного подключения нужен curl.' >&2
        exit 41
    fi
    echo 'Резервное подключение к GitHub с проверкой TLS' >&2
    code=42
    for ip in 185.199.108.133 185.199.109.133 185.199.110.133 185.199.111.133; do
        rm -f "$part"
        if curl -q -4 -fsS --noproxy '*' --connect-timeout 2 --max-time "$limit" --resolve "raw.githubusercontent.com:443:$ip" -o "$part" "$url"; then
            if test -s "$part"; then mv "$part" "$dest" || exit 42; exit 0; fi
        else
            case $? in 60|35) code=45;; 22) code=46;; 28) code=47;; esac
        fi
    done
    echo "Не удалось получить файл с GitHub ($code)" >&2
    exit "$code"
)
NXEND
. ./fetch.sh
cat > channel.sh <<'NXEND'
#!/bin/sh
set -eu
umask 077

. ./fetch.sh
CHANNEL="${1:-stable}"
KEY="$PWD/release.pub"

case "$CHANNEL" in
    stable) BRANCH=be7000-stable ;;

    *) exit 1 ;;
esac

REF="${NEXUSAND_RELEASE_REF:-$BRANCH}"
if [ "$REF" != "$BRANCH" ]; then
    case "$REF" in
        *[!0-9a-f]*) exit 44 ;;
    esac
    [ "${#REF}" = 40 ] || exit 44
fi
BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/$REF/packages"
DIR="$(mktemp -d /tmp/nexusand-channel.XXXXXX)"
trap "rm -rf -- \"$DIR\"" EXIT

nx_get "$DIR/latest.json" "$BASE/latest.json" 15 >&2
nx_get "$DIR/latest.sig" "$BASE/latest.sig" 15 >&2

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
V=$(jsonfilter -i latest.json -e '@.version')
[ "$(apk version -t "$V" 6.25.0)" = '>' ] || fail "Stale channel"
RELEASE_REF="${NEXUSAND_RELEASE_REF:-be7000-stable}"
base="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/$RELEASE_REF/packages"
for f in manifest.json manifest.sig luci-app-nexusand-$V.apk luci-i18n-nexusand-ru-$V.apk; do
 nx_get "$f" "$base/$V/$f" 45
done
test "$(jsonfilter -i manifest.json -e '@.version')" = "$V"
unset NX_WORKER
./verify.sh "$D" stable
./metadata.sh "$D" "$V"
if [ "$current" = "$V" ]; then echo "Already installed $V"; exit 0; fi
if [ -e /etc/config/forkop ]; then cp -p /etc/config/forkop forkop.before; fi
forkplan(){
 apk add --simulate --verbose "forkop=$FORKVER" > forkplan.txt 2>&1 || { cat forkplan.txt; fail "Forkop simulation failed"; }
 cat forkplan.txt
 awk -v v="$FORKVER" '/^ *[(]/{if (!sub(/^ *[(] *[0-9]+\/ *[0-9]+[)] Installing /,"" ) || $1!="forkop" || $2!="(" v ")") bad=1; n++} END{exit(bad || n!=1)}' forkplan.txt || fail "Unsafe Forkop transaction"
}
if [ "$needfork" = 1 ]; then
 apk_update_retry
 forkplan
fi
if [ -z "$current" ]; then
 set -- "./luci-app-nexusand-$V.apk" "./luci-i18n-nexusand-ru-$V.apk"
 need=0
 if ! grep -Fxq nexusand-0.0.0 before; then
  need=1
  nx_get nexusand-0.0.0.apk https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/9fee9c539624c69bcfe0796034b1597f5253d8a9/packages/0.5.0/nexusand-0.0.0.apk 60
  echo '3254e6d4ec11e07956546cfa39067ab7abee7cd7eb71ca1b47abbf28491b8fc8  nexusand-0.0.0.apk' | sha256sum -c -
  apk adbdump --format json nexusand-0.0.0.apk > backend.json
  [ "$(jsonfilter -i backend.json -e '@.info.arch')" = noarch ] && [ "$(jsonfilter -i backend.json -e '@.info.name')" = nexusand ] && [ "$(jsonfilter -i backend.json -e '@.info.version')" = 0.0.0 ] || fail "Wrong backend"
  set -- ./nexusand-0.0.0.apk "$@"
 fi
 plan(){
  rm -f deps.txt
  apk add --simulate --verbose --allow-untrusted "$@" > plan.txt 2>&1 || { cat plan.txt; return 1; }
  cat plan.txt
  awk -v need="$need" -v deps="$deps" -v nf="$needfork" -v fv="$FORKVER" '/^ *[(]/ {
   if (!sub(/^ *[(] *[0-9]+\/ *[0-9]+[)] Installing /,"")) bad=1
   if ($1=="luci-app-nexusand") a++
   else if ($1=="luci-i18n-nexusand-ru") b++
   else if ($1=="nexusand") n++
   else if ($1=="forkop" && nf==1 && $2=="(" fv ")") f++
   else if (deps==1 && $1 ~ /^(ucode-mod-(fs|resolv|socket|ubus|uloop|uci)|ip-tiny|ip-full|kmod-nf-tproxy|kmod-nft-tproxy|kmod-nft-nat)$/) print $1 > "deps.txt"
   else bad=1
  } END{exit (bad || a!=1 || b!=1 || n+0!=need || f+0!=nf)}' plan.txt || fail "Unsafe APK transaction"
 }
 deps=0
 if [ "$needfork" = 1 ]; then
  deps=1
  plan "$@" "forkop=$FORKVER" || fail "Missing compatible dependencies"
 elif ! plan --network=no "$@"; then
  deps=1
  apk_update_retry
  plan "$@" || fail "Missing compatible dependencies"
 fi
 echo "SIMULATION OK"
 [ "$mode" = install ] || exit 0
 backup
 [ ! -f /etc/config/nexusand ] || cp -p /etc/config/nexusand "$save/config.before"
 install_deps(){
  set --
  while read -r dep; do set -- "$@" "$dep"; done < deps.txt
  [ "$#" -gt 0 ] || return 0
  apk add --simulate --verbose "$@" > depplan
  awk 'NR==FNR{allow[$1]=1;next} /^ *[(]/{if (!sub(/^ *[(] *[0-9]+\/ *[0-9]+[)] Installing /,"") || !($1 in allow)) exit 1}' deps.txt depplan || fail "Dependency change"
  apk add "$@"
 }
 if [ "$needfork" = 1 ]; then
  forkplan
  apk add "forkop=$FORKVER"
  apk info -v | grep -Fxq "forkop-$FORKVER" || fail "Forkop install mismatch. Backup $save"
  test -s /etc/config/forkop || fail "Missing Forkop configuration. Backup $save"
  if [ -f forkop.before ]; then cmp /etc/config/forkop forkop.before || fail "Forkop configuration changed. Backup $save"; else cp -p /etc/config/forkop forkop.before; fi
  needfork=0
 fi
 if [ -s deps.txt ]; then install_deps; fi
 deps=0
 plan --network=no "$@" || fail "Offline check failed"
 apk add --network=no --allow-untrusted "$@"
 [ ! -f "$save/config.before" ] || cmp /etc/config/nexusand "$save/config.before" || fail "Configuration changed. Backup $save"
else
 ./install.sh "$D" "$V" check stable
 [ "$mode" = install ] || exit 0
 backup
 ./install.sh "$D" "$V" install stable
fi
cmp /etc/config/forkop forkop.before || fail "Forkop config changed. Backup $save"
test -s /etc/config/nexusand || fail "NEXUS-AND config missing. Backup $save"
apk info -v > after
if [ -z "$current" ]; then
 while IFS= read -r n; do grep -Fxq "$n" after || fail "Existing package changed: $n. Backup $save"; done < before
fi
for n in "forkop-$FORKVER" "luci-app-nexusand-$V" "luci-i18n-nexusand-ru-$V" nexusand-0.0.0 sing-box-forkop-1.14.4-r1; do grep -Fxq "$n" after || fail "Missing $n"; done
id=$(echo "$V" | tr -d .)
view=/www/luci-static/resources/view/nexusand
test -s "$view/main_$id.js" && grep -Fq "view.nexusand.main_$id as main" "$view/nexusand_$id.js" && grep -Fq "nexusand/nexusand_$id" /usr/share/luci/menu.d/luci-app-nexusand.json || fail "LuCI assets mismatch"
rm -f /tmp/luci-indexcache*
exec 8>&- 9>&-
/etc/init.d/rpcd reload
echo "Xiaomi BE7000 $V installed"
