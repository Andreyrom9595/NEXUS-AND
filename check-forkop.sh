#!/bin/sh
set -eu
fail(){ echo "STOP: $*";exit 1; }
. /etc/openwrt_release
board=$(cat /tmp/sysinfo/board_name)
echo "$board $DISTRIB_RELEASE $DISTRIB_TARGET $DISTRIB_ARCH"
p=$(apk info -v)
echo "$p" | grep -E '^(luci-app-)?(forkop|nexusand|podkop|sing-box)-' || :
[ "$DISTRIB_RELEASE/$DISTRIB_TARGET/$DISTRIB_ARCH" = 25.12.4/mediatek/filogic/aarch64_cortex-a53 ] || fail "Другая платформа"
echo "$p" | grep -Eq '^forkop-2\.0\.0(-r[0-9]+)?$' || fail "Нужен Forkop 2.0.0"
echo "$p" | grep -Fxq sing-box-forkop-1.14.4-r1 || fail "Другая версия ядра"
[ "$(uci -q get forkop.settings.config_version)" = 2.0.0 ] || fail "Другой формат настроек"
/etc/init.d/forkop enabled || fail "Нет автозапуска"
[ "$(/usr/bin/forkop get_status | jsonfilter -e '@.running')" = 1 ] || fail "Не подтверждён запуск"
set --
for pkg in $(echo "$p" | grep -E '^(forkop|luci-app-forkop|luci-i18n-forkop-[a-zA-Z_-]+)-[0-9]'); do
 name=$(echo "$pkg" | sed 's/-[0-9].*$//')
 set -- "$@" "$name"
done
[ "$#" -gt 0 ] || fail "Список пуст"
echo "Только симуляция удаления, пакеты не меняются"
apk del --network=no --simulate --verbose "$@"
df -k /root
echo "Диагностика завершена. Совместимость требует проверки."
