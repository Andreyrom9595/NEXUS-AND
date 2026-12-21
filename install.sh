#!/bin/sh
set -eu
umask 077
fail() { echo "ERROR: $*" >&2; exit 1; }
MODE="${1:---install}"
case "$MODE" in --install|--check|--info) ;; *) fail "Use --install, --check or --info";; esac
[ "$#" -le 1 ] || fail "Too many arguments"
[ "$(id -u)" = 0 ] || fail "Root required"
[ -r /etc/openwrt_release ] && [ -r /tmp/sysinfo/board_name ] || fail "Запустите команду по SSH на роутере с OpenWrt."
. /etc/openwrt_release
BOARD="$(cat /tmp/sysinfo/board_name)"
ARCH=$(apk --print-arch 2>/dev/null || echo unavailable)
echo "NEXUS-AND · $BOARD · ${DISTRIB_RELEASE:-?} · ${DISTRIB_TARGET:-?} · ${DISTRIB_ARCH:-?} · apk $ARCH"
[ "$ARCH" != unavailable ] || fail "Нужна система с apk. Установка через opkg пока недоступна."
case "$BOARD/$DISTRIB_TARGET" in
 cudy,wbr3000uax-v1-ubootmod/mediatek/filogic) BRANCH=cudy-stable; REF=c943914050bf17d37125797ab84dfb83a7f235d6; HASH=72f7e73b6e8d6083bdeff0b47a4f9e87874681c80bed74c57d5f154d7d54e167 ;;
 xiaomi,be7000/qualcommbe/ipq95xx) BRANCH=be7000-stable; REF=cc3efaae8c309f68923a98b1318bedbb6aa15af0; HASH=3f59564b4582f8ad7fd23f5c031c7d47c59de7c8e48fe9b10ab3cb2556d6fc82 ;;
 xiaomi,be7000*/*|cudy,wbr3000uax-v1-ubootmod/*) fail "Для модели нужна соответствующая прошивка";;
 */mediatek/filogic)
  [ -n "$BOARD" ] && [ "$BOARD" != unknown ] && [ "$BOARD" != generic ] && [ "${DISTRIB_ID:-}" = OpenWrt ] && [ "$DISTRIB_ARCH" = aarch64_cortex-a53 ] && [ "$ARCH" = aarch64 ] || fail "Для этой платформы ещё нет подходящего пакета"
  printf '%s\n' "$DISTRIB_RELEASE" | grep -Eq '^25[.]12[.]([4-9]|[1-9][0-9]+)$' || fail "Нужен OpenWrt 25.12.x от 25.12.4"
  BRANCH=filogic-stable; REF=149309bbf341cac19680f622ef943d7f381da189; HASH=2f613abf3087f03378c8840fd8ec1ffc7bea9a2f5a1c4ac2361ad95a989c64cc ;;
 *) fail "Совместимой сборки нет. Пришлите строку с моделью и версией OpenWrt разработчику. Настройки не изменены." ;;
esac
echo "Канал по платформе — $BRANCH"
[ "$MODE" != --info ] || exit 0
WORK="$(mktemp -d /tmp/nexusand-bootstrap.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
echo "NEXUS-AND Stable: $BOARD ($BRANCH)"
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
nx_get "$WORK/install.sh" "https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/$REF/install.sh" 20
printf '%s  %s\n' "$HASH" "$WORK/install.sh" | sha256sum -c - || fail "Installer checksum mismatch"
sh -n "$WORK/install.sh"
if [ "$BRANCH" = be7000-stable ]; then
    NEXUSAND_RELEASE_REF="$REF" sh "$WORK/install.sh" "$MODE"
else
    sh "$WORK/install.sh" "$MODE"
fi
