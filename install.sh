#!/bin/sh
set -eu
umask 077
fail() { echo "ERROR: $*" >&2; exit 1; }
MODE="${1:---install}"
case "$MODE" in --install|--check) ;; *) fail "Use --install or --check";; esac
[ "$#" -le 1 ] || fail "Too many arguments"
[ "$(id -u)" = 0 ] || fail "Root required"
. /etc/openwrt_release
BOARD="$(cat /tmp/sysinfo/board_name)"
case "$BOARD/$DISTRIB_TARGET" in
 cudy,wbr3000uax-v1-ubootmod/mediatek/filogic) BRANCH=cudy-stable ;;
 xiaomi,be7000/qualcommbe/ipq95xx) BRANCH=be7000-stable ;;
 *) fail "Unsupported device: $BOARD/$DISTRIB_TARGET" ;;
esac
WORK="$(mktemp -d /tmp/nexusand-bootstrap.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
echo "NEXUS-AND Stable: $BOARD ($BRANCH)"
wget -T 60 -O "$WORK/install.sh" "https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/$BRANCH/install.sh"
sh -n "$WORK/install.sh"
sh "$WORK/install.sh" "$MODE"
