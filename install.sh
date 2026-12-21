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
if [ "$BRANCH" != be7000-stable ]; then
 apk info -v > "$WORK/packages"
 if grep -Eq '^(forkop|luci-app-forkop|luci-i18n-forkop-[a-zA-Z_-]+|podkop|luci-app-podkop|sing-box)-[0-9]' "$WORK/packages" || [ -e /etc/init.d/forkop ]; then
  case "$BRANCH" in
 cudy-stable) cat > "$WORK/migrate.sh" <<'NX_MIGRATION_END'
#!/bin/sh
set -eu
umask 077
export LC_ALL=C
fail(){ echo "ERROR: $*" >&2; exit 1; }
case "${1:---check}" in --check) mode=check;; --install) mode=install;; *) fail "Use --check or --install";; esac
[ "$(id -u)" = 0 ]
. /etc/openwrt_release
[ "$(cat /tmp/sysinfo/board_name)" = cudy,wbr3000uax-v1-ubootmod ] && [ "$DISTRIB_TARGET" = mediatek/filogic ] && [ "$DISTRIB_ARCH" = aarch64_cortex-a53 ] && [ "$(apk --print-arch)" = aarch64 ] || fail "Unsupported Cudy"
printf '%s\n' "$DISTRIB_RELEASE" | grep -Eq '^[0-9]{2}[.][0-9]{2}[.](0|[1-9][0-9]*)$' || fail "Unsupported OpenWrt release"
series=${DISTRIB_RELEASE%.*}
if [ "$series" = 25.12 ]; then
 [ "${DISTRIB_RELEASE##*.}" -ge 4 ] || fail "OpenWrt 25.12.4 or newer required"
else
 [ "$(apk version -t "$series" 25.12)" = '>' ] || fail "Old OpenWrt series"
fi


for tool in usign jsonfilter wget sha256sum flock sysupgrade; do command -v "$tool" >/dev/null || fail "Missing $tool"; done
state=/tmp/nexusand-update-state
mkdir -m 700 "$state" 2>/dev/null || :
[ ! -L "$state" ] && [ "$(LC_ALL=C ls -ldn "$state" | awk '{print $1 ":" $3}')" = drwx------:0 ] || exit 1
exec 8>"$state/launch.lock"
flock -n 8 || exit 1
exec 9>"$state/worker.lock"
flock -n 9 || exit 1
D=$(mktemp -d /tmp/nxcudy.XXXXXX)
trap 'rm -rf "$D"' EXIT
cd "$D"
apk info -v > before
test -s before
for pair in nexusand:0.0.0 sing-box-forkop:1.14.4-r1; do
 n=${pair%:*}
 if apk info -e "$n" >/dev/null 2>&1; then grep -Fxq "$n-${pair#*:}" before || fail "Incompatible $n"; fi
done
current=$(sed -n 's/^luci-app-nexusand-//p' before)
lang=$(sed -n 's/^luci-i18n-nexusand-ru-//p' before)
[ "$current" = "$lang" ] || fail "Mixed LuCI versions"
test "$(df -k /overlay | awk 'END{print $4}')" -ge 10240
backup(){
 save=$(mktemp -d /root/nexus-cudy-backup.XXXXXX)
 echo "Backup: $save"
 sysupgrade -b "$save/config.tar.gz"
 gzip -t "$save/config.tar.gz"
 cp before "$save/packages"
}
if grep -Eq '^(podkop|luci-app-podkop|sing-box)-[0-9]' before || [ -e /etc/init.d/podkop ]; then
 grep -E '^(podkop|luci-app-podkop|sing-box)-[0-9]' before || :
 fail "Другой VPN. Ничего не удалено."
fi
migrate=0
profile=transfer
fp=/etc/init.d/forkop
nx=/etc/init.d/nexusand
running(){
 "$1" get_status > status.json 2>/dev/null || return 1
 [ "$(jsonfilter -i status.json -e '@.running')" = 1 ]
}
snapshot(){
 backup
 cp -p /etc/config/forkop "$save/forkop"
 chmod 600 "$save/forkop"
 cmp /etc/config/forkop "$save/forkop"
 echo "Сохраните каталог $save на ПК. В нём могут быть пароли."
}
if grep -Eq '^(forkop|luci-app-forkop|luci-i18n-forkop-[a-zA-Z_-]+)-[0-9]' before || [ -e "$fp" ]; then
 printf '%s\n' '' '  NEXUS-AND  /  Переход с Forkop' '  ───────────────────────────────'
 grep -E '^(forkop|luci-app-forkop|luci-i18n-forkop-|sing-box-forkop)' before || :
 [ -s /etc/config/forkop ] && [ ! -L /etc/config/forkop ] || fail "Нет обычного файла настроек Forkop"
 if [ "$mode" = install ]; then
  [ -t 0 ] || fail "Переход требует интерактивного SSH с локальным доступом"
  printf '%s\n' '' '  1 — Удалить Forkop и установить NEXUS-AND с нуля' '  2 — Только резервная копия' '  3 — Проверка без установки' '  4 — Перенести настройки (нужны APK Forkop)' '  0 — Отмена' ''
  printf 'Ваш выбор [0] > '
  read -r choice || exit 1
  case "$choice" in
   1) profile=clean;;
   4) profile=transfer;;
   2) snapshot; exit 0;;
   3) profile=clean;mode=check;;
   *) echo "Отменено";exit 0;;
  esac
 fi
 [ "$DISTRIB_RELEASE" = 25.12.4 ] || fail "Пилотный переход для OpenWrt 25.12.4"
 grep -Eq '^forkop-2\.0\.0(-r[0-9]+)?$' before || fail "Переход рассчитан на Forkop 2.0.0"
 grep -Fxq sing-box-forkop-1.14.4-r1 before || fail "Требуется установленный sing-box-forkop 1.14.4-r1. Ядро не заменено."
 if grep -Eq '^(nexusand|luci-app-nexusand|luci-i18n-nexusand-ru)-[0-9]' before || [ -L /etc/config/nexusand ] || [ -e /etc/config/nexusand ] || [ -e "$nx" ]; then fail "Обнаружена прежняя установка NEXUS-AND";fi
 [ -x "$fp" ] && "$fp" enabled && running /usr/bin/forkop || fail "Нужен работающий Forkop с автозапуском и командой get_status"
 [ "$profile" = clean ] || [ "$(uci -q get forkop.settings.config_version)" = 2.0.0 ] || fail "Неизвестный формат конфигурации Forkop"
 uci changes > pending
 [ ! -s pending ] || fail "Есть несохранённые изменения UCI"
 awk '/^(forkop|luci-app-forkop|luci-i18n-forkop-[a-zA-Z_-]+)-[0-9]/ {n=$1;sub(/-[0-9].*$/,"",n); print n}' before > oldnames
 grep -qx forkop oldnames || fail "Не найден пакет Forkop"
 migrate=1
fi
space_ok(){
 [ "$(df -k /root | awk 'END{print $(NF-2)}')" -ge 16384 ] || fail "Нужно 16 МиБ свободно для перехода"
}
rollback_set(){
 mkdir "$1/restore"
 while read -r n; do
  ver=$(sed -n "s/^$n-//p" before)
  [ -n "$ver" ] || fail "Версия $n не найдена"
  echo "Проверка пакета для возврата $n $ver"
  f="$1/restore/$n-$ver.apk"
  if ! (cd "$1/restore" && apk fetch "$n=$ver");then
   found=0
   for dir in /root/forkop-apk /etc/apk/cache /var/cache/apk /tmp/apk;do
    for src in "$dir/$n-$ver.apk" "$dir/$n-$ver".*.apk;do
     [ -s "$src" ] && [ -f "$src" ] && [ ! -L "$src" ] || continue
     cp "$src" "$f"
     apk verify "$f" >/dev/null 2>&1 || continue
     echo "Найден подписанный APK в $dir"
     found=1
     break 2
    done
   done
   if [ "$found" != 1 ];then
    if [ "$profile" = clean ];then
     can_restore=0
     echo "Пакет $n недоступен. Автоматический откат невозможен."
     return 0
    fi
    echo "Нет проверенного APK для отката. Нужны исходные подписанные пакеты в /root/forkop-apk/"
    while read -r pkg;do grep -E "^$pkg-[0-9]" before | sed 's/$/.apk/';done < oldnames
    safe_del $(cat oldnames) || echo "План удаления также требует проверки"
    fail "Forkop сохранён, переход отменён."
   fi
  fi
  test -s "$f" && apk verify "$f" && apk adbdump --format json "$f" > old.json || fail "Не подтверждён архив $n"
  [ "$(jsonfilter -i old.json -e '@.info.name')" = "$n" ] && [ "$(jsonfilter -i old.json -e '@.info.version')" = "$ver" ] || fail "Другой пакет возврата"
 done < oldnames
}
retain_deps(){
 set -- $(cat keep.names)
 [ "$#" -gt 0 ] || return 0
 echo "Сохранить как явно установленные: $*"
 apk add --network=no --simulate --verbose "$@" > keep.plan 2>&1 || { cat keep.plan;return 1; }
 awk '/^[[:space:]]*\(/{bad=1} END{exit bad}' keep.plan || { cat keep.plan;return 1; }
 if [ "$stage" = commit ];then
  apk info -v | sort > keep.before
  apk add --network=no "$@"
  apk info -v | sort > keep.after
  cmp keep.before keep.after || fail "Состав пакетов изменился"
 fi
}
safe_del(){
 # apk removes only the named packages. Refuse changes to dependencies or the core.
 apk del --network=no --simulate --verbose "$@" > remove.plan 2>&1 || { cat remove.plan;return 1; }
 echo "Симуляция APK, пакеты пока не удаляются"
 cat remove.plan
 awk -v stage="${stage:-strict}" 'NR==FNR{need[$1]=1;next}
  /^[[:space:]]*\(/{
   if(!sub(/^[[:space:]]*\( *[0-9]+\/ *[0-9]+\) (Purging|Removing) /,""))bad=1
   if(stage=="preview" && $1 ~ /^(kmod-nft-tproxy|kmod-nf-tproxy|ucode-mod-resolv|ucode-mod-socket|ip-tiny)$/){print $1;next}
   if(!($1 in need))bad=1
   delete need[$1]
  } END{for(n in need)bad=1;exit bad}' oldnames remove.plan > keep.names
}
prepare(){
 space_ok
 can_restore=1
 rollback_set "$D"
 set -- $(cat oldnames)
 stage=preview
 safe_del "$@" || fail "APK собирается менять посторонние пакеты или ядро"
 retain_deps || fail "Не удаётся сохранить зависимости без изменения версий"
 echo "Предварительная проверка завершена. Итоговый план проверяется перед остановкой Forkop."
 [ "$mode" = install ] || exit 0
 snapshot
 if [ "$can_restore" = 1 ];then cp -R restore "$save/";fi
 if [ -d /etc/sing-box ];then
  tar -cf "$save/shared.tar" -C / etc/sing-box
  tar -tf "$save/shared.tar" >/dev/null
 fi
 cp oldnames "$save/"
 space_ok
 echo "Будут установлены NEXUS-AND и зависимости. Удалятся только перечисленные пакеты Forkop. Ядро сохраняется."
 echo "VPN временно отключится, возможны потеря SSH и прямой выход в интернет. Нужен локальный доступ. Перенос подписок не гарантирован."
 if [ "$profile" = clean ];then
  echo "Чистая установка. VPN останется выключенным до ручной настройки."
 else
  echo "Перенос настроек Forkop с попыткой запуска VPN."
 fi
 if [ "$can_restore" = 0 ];then
  echo "Скопируйте $save на ПК. Копия настроек не содержит установочных пакетов Forkop."
  echo "При сбое VPN может остаться недоступным. Автоматического отката нет."
 else
  echo "Скопируйте $save на ПК до продолжения."
 fi
 printf '%s\n' '' 'Удалить Forkop и установить NEXUS-AND?' '  1 — Да, удалить Forkop' '  2 — Нет, отменить'
 printf 'Подтверждение [2] > '
 read -r answer || exit 1
 [ "$answer" = 1 ] || { echo "Отменено. Forkop сохранён.";exit 0; }
}
restore_old(){
 echo "Попытка возврата Forkop. Копия $save"
 if [ -x "$nx" ];then
  "$nx" disable || :
  "$nx" stop || :
 fi
 if [ -x "$fp" ] && running /usr/bin/forkop;then
  "$fp" enable || return 1
  echo "Forkop продолжает работать";return 0
 fi
 if pidof sing-box >/dev/null;then echo "Есть запущенный sing-box. Второй VPN не запускаю.";return 1;fi
 if [ -f "$save/shared.tar" ]; then tar -xf "$save/shared.tar" -C / || return 1;fi
 if [ "$can_restore" = 1 ];then
  apk add --network=no "$save"/restore/*.apk || return 1
 elif [ ! -x "$fp" ];then
  echo "Forkop удалён. Нужна ручная переустановка. Настройки в $save" >&2
  return 1
 fi
 cp -p "$save/forkop" /etc/config/forkop || return 1
 "$fp" enable && "$fp" start 8>&- 9>&- && wait_running /usr/bin/forkop || return 1
 echo "Forkop запущен. Возможны оставшиеся пакеты NEXUS-AND. Проверьте DNS и маршруты."
}
wait_running(){
 for i in 1 2 3 4 5 6 7 8 9 10; do
  if running "$1";then return 0;fi
  sleep 2
 done
 return 1
}
finish(){
 rc=$?
 trap - EXIT
 trap '' HUP INT TERM
 set +e
 if [ "$armed" = 1 ];then
  restore_old || echo "Возврат не подтверждён! Сохранена копия $save" >&2
  rc=1
 fi
 rm -rf "$D"
 exit "$rc"
}
handover(){
 set -- $(cat oldnames)
 cmp "$save/forkop" /etc/config/forkop || fail "Настройки изменились"
 uci changes > pending
 [ ! -s pending ] || fail "Есть изменения UCI"
 stage=commit
 retain_deps || fail "Ошибка сохранения зависимостей"
 stage=strict
 safe_del "$@" || fail "Удаление заденет зависимости. Forkop сохранён."
 "$fp" enabled && running /usr/bin/forkop || fail "Проверьте состояние Forkop"
 armed=1
 trap finish EXIT
 trap 'exit 1' HUP INT TERM
 "$fp" disable
 "$fp" stop
 if pidof sing-box >/dev/null;then fail "Служба sing-box ещё работает";fi
 apk del --network=no "$@"
 [ ! -e "$fp" ] || fail "Осталась служба Forkop"
 apk info -v > final
 grep -Fxq sing-box-forkop-1.14.4-r1 final
 while read -r n;do if apk info -e "$n" >/dev/null 2>&1;then fail "Остался $n";fi;done < oldnames
}
activate(){
 [ ! -L /etc/config/nexusand ] || fail "Небезопасный путь настроек"
 if [ "$profile" = clean ];then
  "$nx" disable
  "$nx" stop
  if "$nx" enabled || pidof sing-box >/dev/null;then fail "Не подтверждена остановка VPN";fi
  /etc/init.d/rpcd reload
  sleep 3
  ubus list | grep -Fxq nexusand.update || fail "Служба обновлений недоступна"
  armed=0
  echo "Чистая установка завершена. VPN выключен. Настройте серверы и включите автозапуск. Копия $save"
  return 0
 fi
 cp "$save/forkop" /etc/config/nexusand
 chmod 600 /etc/config/nexusand
 if [ "$(uci -q get nexusand.settings.unmatched_dns_mode || :)" = forkop ];then
  uci set nexusand.settings.unmatched_dns_mode=nexusand
  uci commit nexusand
 fi
 uci -q show nexusand >/dev/null
 "$nx" enable
 "$nx" start 8>&- 9>&-
 wait_running /usr/bin/nexusand || fail "Запуск NEXUS-AND не подтверждён"
 /etc/init.d/rpcd reload 8>&- 9>&-
 sleep 3
 ubus list | grep -Fxq nexusand.update || fail "Служба обновлений недоступна"
 running /usr/bin/nexusand || fail "Проверка NEXUS-AND не прошла"
 armed=0
 echo "NEXUS-AND запущен. Проверьте подписки и выход VPN. Копия $save"
}
install_with_status(){
 previous=unknown
 if ubus call service list '{"name":"nexusand-release-check"}' > previous.json && [ "$(tr -d '[:space:]' < previous.json)" = '{}' ];then previous=absent;fi
 result=0
 apk add --allow-untrusted --network=no "$@" > transaction.log 2>&1 || result=$?
 if [ "$result" != 0 ];then cat transaction.log;return "$result";fi
 if ubus call service list '{"name":"nexusand-release-check"}' > current.json &&
    jsonfilter -i current.json -e '@["nexusand-release-check"].instances[*].running' > states &&
    [ "$(grep -cx true states)" -ge 4 ] && ! grep -qx false states;then
  if [ "$previous" = absent ];then
   sed '/^Command failed: ubus call service delete { "name": "nexusand-release-check" } (Not found)$/d' transaction.log
  else
   cat transaction.log
  fi
  echo "Служба nexusand-release-check запущена."
 else
  cat transaction.log
  echo "Внимание! Запуск всех процессов nexusand-release-check не подтверждён. Проверьте автообновление и Telegram." >&2
 fi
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

printf '%s\n' "$DISTRIB_RELEASE" | grep -Eq '^[0-9]{2}[.][0-9]{2}[.](0|[1-9][0-9]*)$' || fail "Unsupported OpenWrt release"
series=${DISTRIB_RELEASE%.*}
if [ "$series" = 25.12 ]; then
 [ "${DISTRIB_RELEASE##*.}" -ge 4 ] || fail "OpenWrt 25.12.4 or newer required"
else
 [ "$(apk version -t "$series" 25.12)" = '>' ] || fail "Old OpenWrt series"
fi

[ "$(field '@.openwrt_series')" = "$series" ] \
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
if grep -q "^luci-app-nexusand-" before; then
test -s /etc/config/nexusand || fail "Missing configuration"
installed=$(apk info -v)
for pkg in nexusand-0.0.0 sing-box-forkop-1.14.4-r1; do
 echo "$installed" | grep -Fxq "$pkg" || fail "Unsupported baseline"
done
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
    stable) BRANCH=cudy-stable ;;

    *) exit 1 ;;
esac

BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/$BRANCH/packages"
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

[ "$(field '@.board')" = cudy,wbr3000uax-v1-ubootmod ]
cat "$DIR/latest.json"

NXEND
chmod 700 ./*.sh
./channel.sh stable > latest.json
V=$(jsonfilter -i latest.json -e '@.version')
[ "$(apk version -t "$V" 6.26.0)" = '>' ] || fail "Stale channel"
base=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/cudy-stable/packages
for f in manifest.json manifest.sig luci-app-nexusand-$V.apk luci-i18n-nexusand-ru-$V.apk; do
 nx_get "$f" "$base/$V/$f" 45
done
test "$(jsonfilter -i manifest.json -e '@.version')" = "$V"
unset NX_WORKER
if [ "$current" = "$V" ]; then
 ./verify.sh "$D" stable
 ./metadata.sh "$D" "$V"
 echo "Already installed $V"
 exit 0
fi
if [ -z "$current" ]; then
 ./verify.sh "$D" stable
 ./metadata.sh "$D" "$V"
 set -- "./luci-app-nexusand-$V.apk" "./luci-i18n-nexusand-ru-$V.apk"
 basepkgs=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/9fee9c539624c69bcfe0796034b1597f5253d8a9/packages/0.5.0
 if ! grep -Fxq nexusand-0.0.0 before; then
  nx_get nexusand-0.0.0.apk "$basepkgs/nexusand-0.0.0.apk" 60
  echo '3254e6d4ec11e07956546cfa39067ab7abee7cd7eb71ca1b47abbf28491b8fc8  nexusand-0.0.0.apk' | sha256sum -c -
  set -- ./nexusand-0.0.0.apk "$@"
 fi
 if ! grep -Fxq sing-box-forkop-1.14.4-r1 before; then
  core=sing-box-forkop_1.14.4-r1_base_aarch64_cortex-a53.apk
  nx_get "$core" "$basepkgs/$core" 120
  echo "1c215f169a495e158491b8ff3416bc62c86dae809a9d377c720f0293ef3e674d  $core" | sha256sum -c -
  set -- "./$core" "$@"
 fi
 apk update
 simulate() {
  apk add --simulate --verbose --allow-untrusted "$@" > plan 2>&1 || { cat plan; fail "Simulation failed"; }
  cat plan
  awk '/^\(/ {
    if($0 !~ /^\( *[0-9]+\/ *[0-9]+\) Installing /) bad=1
    sub(/^\( *[0-9]+\/ *[0-9]+\) Installing /,"")
    if ($1=="luci-app-nexusand") a++
    if ($1=="luci-i18n-nexusand-ru") b++
    if ($1 ~ /^(forkop|luci-app-forkop|podkop|sing-box)$/) bad=1
  } END{exit (bad || a!=1 || b!=1)}' plan || fail "Unsafe plan"
 }
 simulate "$@"
 echo "SIMULATION OK"
 if [ "$migrate" = 1 ];then prepare;fi
 [ "$mode" = install ] || exit 0
 if [ "$migrate" = 0 ];then backup;fi
 if [ -f /etc/config/nexusand ]; then cp -p /etc/config/nexusand "$save/config.before"; fi
 # Resolve dependencies from trusted repositories before local installation.
 awk '/^\( *[0-9]+\/ *[0-9]+\) Installing / {
  sub(/^\( *[0-9]+\/ *[0-9]+\) Installing /,"")
  if ($1 !~ /^(luci-app-nexusand|luci-i18n-nexusand-ru|nexusand|sing-box-forkop)$/) print $1
 }' plan > deps
 install_deps(){
  set --
  while read -r dep; do
   case "$dep" in ""|-*|*[!a-zA-Z0-9+_.-]*) fail "Unexpected dependency";; esac
   set -- "$@" "$dep"
  done < deps
  if [ "$#" -gt 0 ]; then
   apk add --simulate --verbose "$@" > depplan
   awk '/^\(/ && !/ Installing / {exit 1}' depplan || fail "Dependency change"
   apk add "$@"
  fi
 }
 install_deps
 simulate --network=no "$@"
 if [ "$migrate" = 1 ];then handover;simulate --network=no "$@";fi
 install_with_status "$@"
 [ ! -f "$save/config.before" ] || cmp /etc/config/nexusand "$save/config.before" || fail "Config changed. Backup $save"
else
 ./install.sh "$D" "$V" check stable
 [ "$mode" = install ] || exit 0
 backup
 ./install.sh "$D" "$V" install stable
fi
apk info -v > after
for n in "luci-app-nexusand-$V" "luci-i18n-nexusand-ru-$V" nexusand-0.0.0 sing-box-forkop-1.14.4-r1; do grep -Fxq "$n" after || fail "Missing $n"; done
id=$(echo "$V" | tr -d .)
view=/www/luci-static/resources/view/nexusand
test -s "$view/main_$id.js" && grep -Fq "view.nexusand.main_$id as main" "$view/nexusand_$id.js" && grep -Fq "nexusand/nexusand_$id" /usr/share/luci/menu.d/luci-app-nexusand.json || fail "LuCI assets mismatch"
rm -f /tmp/luci-indexcache*
if [ "$migrate" = 1 ];then activate;fi
exec 8>&- 9>&-
if [ "$migrate" = 0 ]; then /etc/init.d/rpcd reload;fi
echo "Cudy $V installed"
NX_MIGRATION_END
 ;;
 filogic-stable) cat > "$WORK/migrate.sh" <<'NX_MIGRATION_END'
#!/bin/sh
set -eu
umask 077
export LC_ALL=C
fail(){ echo "ERROR: $*" >&2; exit 1; }
case "${1:---check}" in --check) mode=check;; --install) mode=install;; *) fail "Use --check or --install";; esac
[ "$(id -u)" = 0 ]
. /etc/openwrt_release
actual_board="$(cat /tmp/sysinfo/board_name)"
case "$actual_board" in ''|unknown|generic|xiaomi,be7000*|cudy,wbr3000uax-v1-ubootmod) fail "Недопустимая модель для общего канала";; esac
[ "${DISTRIB_ID:-}" = OpenWrt ] && [ "$DISTRIB_TARGET" = mediatek/filogic ] && [ "$DISTRIB_ARCH" = aarch64_cortex-a53 ] && [ "$(apk --print-arch)" = aarch64 ] || fail "Нужен OpenWrt / mediatek/filogic / aarch64_cortex-a53"
case "$DISTRIB_RELEASE" in 25.12.*) ;; *) fail "Нужен выпуск OpenWrt 25.12.x от 25.12.4";; esac
printf '%s\n' "$DISTRIB_RELEASE" | grep -Eq '^[0-9]{2}[.][0-9]{2}[.](0|[1-9][0-9]*)$' || fail "Unsupported OpenWrt release"
series=${DISTRIB_RELEASE%.*}
if [ "$series" = 25.12 ]; then
 [ "${DISTRIB_RELEASE##*.}" -ge 4 ] || fail "OpenWrt 25.12.4 or newer required"
else
 [ "$(apk version -t "$series" 25.12)" = '>' ] || fail "Old OpenWrt series"
fi


for tool in usign jsonfilter wget sha256sum flock sysupgrade; do command -v "$tool" >/dev/null || fail "Missing $tool"; done
state=/tmp/nexusand-update-state
mkdir -m 700 "$state" 2>/dev/null || :
[ ! -L "$state" ] && [ "$(LC_ALL=C ls -ldn "$state" | awk '{print $1 ":" $3}')" = drwx------:0 ] || exit 1
exec 8>"$state/launch.lock"
flock -n 8 || exit 1
exec 9>"$state/worker.lock"
flock -n 9 || exit 1
D=$(mktemp -d /tmp/nxcudy.XXXXXX)
trap 'rm -rf "$D"' EXIT
cd "$D"
apk info -v > before
test -s before
for pair in nexusand:0.0.0 sing-box-forkop:1.14.4-r1; do
 n=${pair%:*}
 if apk info -e "$n" >/dev/null 2>&1; then grep -Fxq "$n-${pair#*:}" before || fail "Incompatible $n"; fi
done
current=$(sed -n 's/^luci-app-nexusand-//p' before)
lang=$(sed -n 's/^luci-i18n-nexusand-ru-//p' before)
[ "$current" = "$lang" ] || fail "Mixed LuCI versions"
volume=/
if awk '$2=="/overlay"{found=1} END{exit !found}' /proc/mounts; then volume=/overlay; fi
space=$(df -k "$volume" | awk 'END{print $(NF-2)}')
echo "Свободно на $volume — $space КиБ"
[ "$space" -ge 10240 ] || fail "Недостаточно места для проверки и копии"
if [ -z "$current" ]; then
 need=16384
 grep -Fxq sing-box-forkop-1.14.4-r1 before || need=49152
 [ "$space" -ge "$need" ] || fail "Для новой установки предусмотрен запас $need КиБ. Установка остановлена."
fi
backup(){
 save=$(mktemp -d /root/nexus-filogic-backup.XXXXXX)
 echo "Backup: $save"
 sysupgrade -b "$save/config.tar.gz"
 gzip -t "$save/config.tar.gz"
 cp before "$save/packages"
}
if grep -Eq '^(podkop|luci-app-podkop|sing-box)-[0-9]' before || [ -e /etc/init.d/podkop ]; then
 grep -E '^(podkop|luci-app-podkop|sing-box)-[0-9]' before || :
 fail "Другой VPN. Ничего не удалено."
fi
migrate=0
profile=transfer
fp=/etc/init.d/forkop
nx=/etc/init.d/nexusand
running(){
 "$1" get_status > status.json 2>/dev/null || return 1
 [ "$(jsonfilter -i status.json -e '@.running')" = 1 ]
}
snapshot(){
 backup
 cp -p /etc/config/forkop "$save/forkop"
 chmod 600 "$save/forkop"
 cmp /etc/config/forkop "$save/forkop"
 echo "Сохраните каталог $save на ПК. В нём могут быть пароли."
}
if grep -Eq '^(forkop|luci-app-forkop|luci-i18n-forkop-[a-zA-Z_-]+)-[0-9]' before || [ -e "$fp" ]; then
 printf '%s\n' '' '  NEXUS-AND  /  Переход с Forkop' '  ───────────────────────────────'
 grep -E '^(forkop|luci-app-forkop|luci-i18n-forkop-|sing-box-forkop)' before || :
 [ -s /etc/config/forkop ] && [ ! -L /etc/config/forkop ] || fail "Нет обычного файла настроек Forkop"
 if [ "$mode" = install ]; then
  [ -t 0 ] || fail "Переход требует интерактивного SSH с локальным доступом"
  printf '%s\n' '' '  1 — Удалить Forkop и установить NEXUS-AND с нуля' '  2 — Только резервная копия' '  3 — Проверка без установки' '  4 — Перенести настройки (нужны APK Forkop)' '  0 — Отмена' ''
  printf 'Ваш выбор [0] > '
  read -r choice || exit 1
  case "$choice" in
   1) profile=clean;;
   4) profile=transfer;;
   2) snapshot; exit 0;;
   3) profile=clean;mode=check;;
   *) echo "Отменено";exit 0;;
  esac
 fi
 [ "$DISTRIB_RELEASE" = 25.12.4 ] || fail "Пилотный переход для OpenWrt 25.12.4"
 grep -Eq '^forkop-2\.0\.0(-r[0-9]+)?$' before || fail "Переход рассчитан на Forkop 2.0.0"
 grep -Fxq sing-box-forkop-1.14.4-r1 before || fail "Требуется установленный sing-box-forkop 1.14.4-r1. Ядро не заменено."
 if grep -Eq '^(nexusand|luci-app-nexusand|luci-i18n-nexusand-ru)-[0-9]' before || [ -L /etc/config/nexusand ] || [ -e /etc/config/nexusand ] || [ -e "$nx" ]; then fail "Обнаружена прежняя установка NEXUS-AND";fi
 [ -x "$fp" ] && "$fp" enabled && running /usr/bin/forkop || fail "Нужен работающий Forkop с автозапуском и командой get_status"
 [ "$profile" = clean ] || [ "$(uci -q get forkop.settings.config_version)" = 2.0.0 ] || fail "Неизвестный формат конфигурации Forkop"
 uci changes > pending
 [ ! -s pending ] || fail "Есть несохранённые изменения UCI"
 awk '/^(forkop|luci-app-forkop|luci-i18n-forkop-[a-zA-Z_-]+)-[0-9]/ {n=$1;sub(/-[0-9].*$/,"",n); print n}' before > oldnames
 grep -qx forkop oldnames || fail "Не найден пакет Forkop"
 migrate=1
fi
space_ok(){
 [ "$(df -k /root | awk 'END{print $(NF-2)}')" -ge 16384 ] || fail "Нужно 16 МиБ свободно для перехода"
}
rollback_set(){
 mkdir "$1/restore"
 while read -r n; do
  ver=$(sed -n "s/^$n-//p" before)
  [ -n "$ver" ] || fail "Версия $n не найдена"
  echo "Проверка пакета для возврата $n $ver"
  f="$1/restore/$n-$ver.apk"
  if ! (cd "$1/restore" && apk fetch "$n=$ver");then
   found=0
   for dir in /root/forkop-apk /etc/apk/cache /var/cache/apk /tmp/apk;do
    for src in "$dir/$n-$ver.apk" "$dir/$n-$ver".*.apk;do
     [ -s "$src" ] && [ -f "$src" ] && [ ! -L "$src" ] || continue
     cp "$src" "$f"
     apk verify "$f" >/dev/null 2>&1 || continue
     echo "Найден подписанный APK в $dir"
     found=1
     break 2
    done
   done
   if [ "$found" != 1 ];then
    if [ "$profile" = clean ];then
     can_restore=0
     echo "Пакет $n недоступен. Автоматический откат невозможен."
     return 0
    fi
    echo "Нет проверенного APK для отката. Нужны исходные подписанные пакеты в /root/forkop-apk/"
    while read -r pkg;do grep -E "^$pkg-[0-9]" before | sed 's/$/.apk/';done < oldnames
    safe_del $(cat oldnames) || echo "План удаления также требует проверки"
    fail "Forkop сохранён, переход отменён."
   fi
  fi
  test -s "$f" && apk verify "$f" && apk adbdump --format json "$f" > old.json || fail "Не подтверждён архив $n"
  [ "$(jsonfilter -i old.json -e '@.info.name')" = "$n" ] && [ "$(jsonfilter -i old.json -e '@.info.version')" = "$ver" ] || fail "Другой пакет возврата"
 done < oldnames
}
retain_deps(){
 set -- $(cat keep.names)
 [ "$#" -gt 0 ] || return 0
 echo "Сохранить как явно установленные: $*"
 apk add --network=no --simulate --verbose "$@" > keep.plan 2>&1 || { cat keep.plan;return 1; }
 awk '/^[[:space:]]*\(/{bad=1} END{exit bad}' keep.plan || { cat keep.plan;return 1; }
 if [ "$stage" = commit ];then
  apk info -v | sort > keep.before
  apk add --network=no "$@"
  apk info -v | sort > keep.after
  cmp keep.before keep.after || fail "Состав пакетов изменился"
 fi
}
safe_del(){
 # apk removes only the named packages. Refuse changes to dependencies or the core.
 apk del --network=no --simulate --verbose "$@" > remove.plan 2>&1 || { cat remove.plan;return 1; }
 echo "Симуляция APK, пакеты пока не удаляются"
 cat remove.plan
 awk -v stage="${stage:-strict}" 'NR==FNR{need[$1]=1;next}
  /^[[:space:]]*\(/{
   if(!sub(/^[[:space:]]*\( *[0-9]+\/ *[0-9]+\) (Purging|Removing) /,""))bad=1
   if(stage=="preview" && $1 ~ /^(kmod-nft-tproxy|kmod-nf-tproxy|ucode-mod-resolv|ucode-mod-socket|ip-tiny)$/){print $1;next}
   if(!($1 in need))bad=1
   delete need[$1]
  } END{for(n in need)bad=1;exit bad}' oldnames remove.plan > keep.names
}
prepare(){
 space_ok
 can_restore=1
 rollback_set "$D"
 set -- $(cat oldnames)
 stage=preview
 safe_del "$@" || fail "APK собирается менять посторонние пакеты или ядро"
 retain_deps || fail "Не удаётся сохранить зависимости без изменения версий"
 echo "Предварительная проверка завершена. Итоговый план проверяется перед остановкой Forkop."
 [ "$mode" = install ] || exit 0
 snapshot
 if [ "$can_restore" = 1 ];then cp -R restore "$save/";fi
 if [ -d /etc/sing-box ];then
  tar -cf "$save/shared.tar" -C / etc/sing-box
  tar -tf "$save/shared.tar" >/dev/null
 fi
 cp oldnames "$save/"
 space_ok
 echo "Будут установлены NEXUS-AND и зависимости. Удалятся только перечисленные пакеты Forkop. Ядро сохраняется."
 echo "VPN временно отключится, возможны потеря SSH и прямой выход в интернет. Нужен локальный доступ. Перенос подписок не гарантирован."
 if [ "$profile" = clean ];then
  echo "Чистая установка. VPN останется выключенным до ручной настройки."
 else
  echo "Перенос настроек Forkop с попыткой запуска VPN."
 fi
 if [ "$can_restore" = 0 ];then
  echo "Скопируйте $save на ПК. Копия настроек не содержит установочных пакетов Forkop."
  echo "При сбое VPN может остаться недоступным. Автоматического отката нет."
 else
  echo "Скопируйте $save на ПК до продолжения."
 fi
 printf '%s\n' '' 'Удалить Forkop и установить NEXUS-AND?' '  1 — Да, удалить Forkop' '  2 — Нет, отменить'
 printf 'Подтверждение [2] > '
 read -r answer || exit 1
 [ "$answer" = 1 ] || { echo "Отменено. Forkop сохранён.";exit 0; }
}
restore_old(){
 echo "Попытка возврата Forkop. Копия $save"
 if [ -x "$nx" ];then
  "$nx" disable || :
  "$nx" stop || :
 fi
 if [ -x "$fp" ] && running /usr/bin/forkop;then
  "$fp" enable || return 1
  echo "Forkop продолжает работать";return 0
 fi
 if pidof sing-box >/dev/null;then echo "Есть запущенный sing-box. Второй VPN не запускаю.";return 1;fi
 if [ -f "$save/shared.tar" ]; then tar -xf "$save/shared.tar" -C / || return 1;fi
 if [ "$can_restore" = 1 ];then
  apk add --network=no "$save"/restore/*.apk || return 1
 elif [ ! -x "$fp" ];then
  echo "Forkop удалён. Нужна ручная переустановка. Настройки в $save" >&2
  return 1
 fi
 cp -p "$save/forkop" /etc/config/forkop || return 1
 "$fp" enable && "$fp" start 8>&- 9>&- && wait_running /usr/bin/forkop || return 1
 echo "Forkop запущен. Возможны оставшиеся пакеты NEXUS-AND. Проверьте DNS и маршруты."
}
wait_running(){
 for i in 1 2 3 4 5 6 7 8 9 10; do
  if running "$1";then return 0;fi
  sleep 2
 done
 return 1
}
finish(){
 rc=$?
 trap - EXIT
 trap '' HUP INT TERM
 set +e
 if [ "$armed" = 1 ];then
  restore_old || echo "Возврат не подтверждён! Сохранена копия $save" >&2
  rc=1
 fi
 rm -rf "$D"
 exit "$rc"
}
handover(){
 set -- $(cat oldnames)
 cmp "$save/forkop" /etc/config/forkop || fail "Настройки изменились"
 uci changes > pending
 [ ! -s pending ] || fail "Есть изменения UCI"
 stage=commit
 retain_deps || fail "Ошибка сохранения зависимостей"
 stage=strict
 safe_del "$@" || fail "Удаление заденет зависимости. Forkop сохранён."
 "$fp" enabled && running /usr/bin/forkop || fail "Проверьте состояние Forkop"
 armed=1
 trap finish EXIT
 trap 'exit 1' HUP INT TERM
 "$fp" disable
 "$fp" stop
 if pidof sing-box >/dev/null;then fail "Служба sing-box ещё работает";fi
 apk del --network=no "$@"
 [ ! -e "$fp" ] || fail "Осталась служба Forkop"
 apk info -v > final
 grep -Fxq sing-box-forkop-1.14.4-r1 final
 while read -r n;do if apk info -e "$n" >/dev/null 2>&1;then fail "Остался $n";fi;done < oldnames
}
activate(){
 [ ! -L /etc/config/nexusand ] || fail "Небезопасный путь настроек"
 if [ "$profile" = clean ];then
  "$nx" disable
  "$nx" stop
  if "$nx" enabled || pidof sing-box >/dev/null;then fail "Не подтверждена остановка VPN";fi
  /etc/init.d/rpcd reload
  sleep 3
  ubus list | grep -Fxq nexusand.update || fail "Служба обновлений недоступна"
  armed=0
  echo "Чистая установка завершена. VPN выключен. Настройте серверы и включите автозапуск. Копия $save"
  return 0
 fi
 cp "$save/forkop" /etc/config/nexusand
 chmod 600 /etc/config/nexusand
 if [ "$(uci -q get nexusand.settings.unmatched_dns_mode || :)" = forkop ];then
  uci set nexusand.settings.unmatched_dns_mode=nexusand
  uci commit nexusand
 fi
 uci -q show nexusand >/dev/null
 "$nx" enable
 "$nx" start 8>&- 9>&-
 wait_running /usr/bin/nexusand || fail "Запуск NEXUS-AND не подтверждён"
 /etc/init.d/rpcd reload 8>&- 9>&-
 sleep 3
 ubus list | grep -Fxq nexusand.update || fail "Служба обновлений недоступна"
 running /usr/bin/nexusand || fail "Проверка NEXUS-AND не прошла"
 armed=0
 echo "NEXUS-AND запущен. Проверьте подписки и выход VPN. Копия $save"
}
install_with_status(){
 previous=unknown
 if ubus call service list '{"name":"nexusand-release-check"}' > previous.json && [ "$(tr -d '[:space:]' < previous.json)" = '{}' ];then previous=absent;fi
 result=0
 apk add --allow-untrusted --network=no "$@" > transaction.log 2>&1 || result=$?
 if [ "$result" != 0 ];then cat transaction.log;return "$result";fi
 if ubus call service list '{"name":"nexusand-release-check"}' > current.json &&
    jsonfilter -i current.json -e '@["nexusand-release-check"].instances[*].running' > states &&
    [ "$(grep -cx true states)" -ge 4 ] && ! grep -qx false states;then
  if [ "$previous" = absent ];then
   sed '/^Command failed: ubus call service delete { "name": "nexusand-release-check" } (Not found)$/d' transaction.log
  else
   cat transaction.log
  fi
  echo "Служба nexusand-release-check запущена."
 else
  cat transaction.log
  echo "Внимание! Запуск всех процессов nexusand-release-check не подтверждён. Проверьте автообновление и Telegram." >&2
 fi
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

printf '%s\n' "$DISTRIB_RELEASE" | grep -Eq '^[0-9]{2}[.][0-9]{2}[.](0|[1-9][0-9]*)$' || fail "Unsupported OpenWrt release"
series=${DISTRIB_RELEASE%.*}
if [ "$series" = 25.12 ]; then
 [ "${DISTRIB_RELEASE##*.}" -ge 4 ] || fail "OpenWrt 25.12.4 or newer required"
else
 [ "$(apk version -t "$series" 25.12)" = '>' ] || fail "Old OpenWrt series"
fi

[ "$(field '@.openwrt_series')" = "$series" ] \
    || fail "Invalid OpenWrt series"

[ "$(field '@.target')" = "mediatek/filogic" ] \
    || fail "Invalid manifest target"

[ "$DISTRIB_TARGET" = "mediatek/filogic" ] \
    || fail "Unsupported target"

[ "$(field '@.architecture')" = "aarch64" ] \
    || fail "Invalid manifest architecture"

[ "$(apk --print-arch)" = "aarch64" ] \
    || fail "Unsupported architecture"

actual_board="$(cat /tmp/sysinfo/board_name)"
case "$actual_board" in ''|unknown|generic|xiaomi,be7000*|cudy,wbr3000uax-v1-ubootmod) fail "Недопустимая модель для общего канала";; esac
[ "${DISTRIB_ID:-}" = OpenWrt ] && [ "$DISTRIB_TARGET" = mediatek/filogic ] && [ "$DISTRIB_ARCH" = aarch64_cortex-a53 ] && [ "$(apk --print-arch)" = aarch64 ] || fail "Нужен OpenWrt / mediatek/filogic / aarch64_cortex-a53"
board=openwrt-filogic-a53
[ "$(field '@.board')" = "$board" ] || fail "Wrong board"
[ "$DISTRIB_ARCH" = aarch64_cortex-a53 ] || fail "Wrong architecture"
if grep -q "^luci-app-nexusand-" before; then
test -s /etc/config/nexusand || fail "Missing configuration"
installed=$(apk info -v)
for pkg in nexusand-0.0.0 sing-box-forkop-1.14.4-r1; do
 echo "$installed" | grep -Fxq "$pkg" || fail "Unsupported baseline"
done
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
    stable) BRANCH=filogic-stable ;;

    *) exit 1 ;;
esac

BASE="https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/$BRANCH/packages"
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

[ "$(field '@.board')" = openwrt-filogic-a53 ]
cat "$DIR/latest.json"

NXEND
chmod 700 ./*.sh
./channel.sh stable > latest.json
V=$(jsonfilter -i latest.json -e '@.version')
[ "$(apk version -t "$V" 6.26.0)" = '>' ] || fail "Stale channel"
base=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/refs/heads/filogic-stable/packages
for f in manifest.json manifest.sig luci-app-nexusand-$V.apk luci-i18n-nexusand-ru-$V.apk; do
 nx_get "$f" "$base/$V/$f" 45
done
test "$(jsonfilter -i manifest.json -e '@.version')" = "$V"
unset NX_WORKER
if [ -n "$current" ] && [ "$current" != "$V" ]; then
 [ "$(apk version -t "$V" "$current")" = '>' ] || fail "Понижение версии запрещено"
fi
if [ "$current" = "$V" ]; then
 ./verify.sh "$D" stable
 ./metadata.sh "$D" "$V"
 echo "Already installed $V"
 exit 0
fi
if [ -z "$current" ]; then
 ./verify.sh "$D" stable
 ./metadata.sh "$D" "$V"
 set -- "./luci-app-nexusand-$V.apk" "./luci-i18n-nexusand-ru-$V.apk"
 basepkgs=https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/9fee9c539624c69bcfe0796034b1597f5253d8a9/packages/0.5.0
 if ! grep -Fxq nexusand-0.0.0 before; then
  nx_get nexusand-0.0.0.apk "$basepkgs/nexusand-0.0.0.apk" 60
  echo '3254e6d4ec11e07956546cfa39067ab7abee7cd7eb71ca1b47abbf28491b8fc8  nexusand-0.0.0.apk' | sha256sum -c -
  set -- ./nexusand-0.0.0.apk "$@"
 fi
 if ! grep -Fxq sing-box-forkop-1.14.4-r1 before; then
  core=sing-box-forkop_1.14.4-r1_base_aarch64_cortex-a53.apk
  nx_get "$core" "$basepkgs/$core" 120
  echo "1c215f169a495e158491b8ff3416bc62c86dae809a9d377c720f0293ef3e674d  $core" | sha256sum -c -
  set -- "./$core" "$@"
 fi
 apk update || fail "Репозитории OpenWrt недоступны"
 simulate() {
  apk add --simulate --verbose --allow-untrusted "$@" > plan 2>&1 || { cat plan; fail "Simulation failed"; }
  cat plan
  awk '/^\(/ {
    if($0 !~ /^\( *[0-9]+\/ *[0-9]+\) Installing /) bad=1
    sub(/^\( *[0-9]+\/ *[0-9]+\) Installing /,"")
    if ($1=="luci-app-nexusand") a++
    if ($1=="luci-i18n-nexusand-ru") b++
    if ($1 ~ /^(forkop|luci-app-forkop|podkop|sing-box)$/) bad=1
  } END{exit (bad || a!=1 || b!=1)}' plan || fail "Unsafe plan"
 }
 simulate "$@"
 echo "SIMULATION OK"
 if [ "$migrate" = 1 ];then prepare;fi
 [ "$mode" = install ] || exit 0
 if [ "$migrate" = 0 ];then backup;fi
 if [ -f /etc/config/nexusand ]; then cp -p /etc/config/nexusand "$save/config.before"; fi
 # Resolve dependencies from trusted repositories before local installation.
 awk '/^\( *[0-9]+\/ *[0-9]+\) Installing / {
  sub(/^\( *[0-9]+\/ *[0-9]+\) Installing /,"")
  if ($1 !~ /^(luci-app-nexusand|luci-i18n-nexusand-ru|nexusand|sing-box-forkop)$/) print $1
 }' plan > deps
 install_deps(){
  set --
  while read -r dep; do
   case "$dep" in ""|-*|*[!a-zA-Z0-9+_.-]*) fail "Unexpected dependency";; esac
   set -- "$@" "$dep"
  done < deps
  if [ "$#" -gt 0 ]; then
   apk add --simulate --verbose "$@" > depplan
   awk '/^\(/ && !/ Installing / {exit 1}' depplan || fail "Dependency change"
   apk add "$@"
  fi
 }
 install_deps
 simulate --network=no "$@"
 if [ "$migrate" = 1 ];then handover;simulate --network=no "$@";fi
 install_with_status "$@"
 [ ! -f "$save/config.before" ] || cmp /etc/config/nexusand "$save/config.before" || fail "Config changed. Backup $save"
else
 ./install.sh "$D" "$V" check stable
 [ "$mode" = install ] || exit 0
 backup
 ./install.sh "$D" "$V" install stable
fi
apk info -v > after
for n in "luci-app-nexusand-$V" "luci-i18n-nexusand-ru-$V" nexusand-0.0.0 sing-box-forkop-1.14.4-r1; do grep -Fxq "$n" after || fail "Missing $n"; done
id=$(echo "$V" | tr -d .)
view=/www/luci-static/resources/view/nexusand
test -s "$view/main_$id.js" && grep -Fq "view.nexusand.main_$id as main" "$view/nexusand_$id.js" && grep -Fq "nexusand/nexusand_$id" /usr/share/luci/menu.d/luci-app-nexusand.json || fail "LuCI assets mismatch"
rm -f /tmp/luci-indexcache*
if [ "$migrate" = 1 ];then activate;fi
exec 8>&- 9>&-
if [ "$migrate" = 0 ]; then /etc/init.d/rpcd reload;fi
echo "NEXUS-AND $V установлен. Откройте LuCI → Службы → NEXUS-AND."
NX_MIGRATION_END
 ;;
  *) fail "Нет перехода для этой платформы";;
  esac
  sh -n "$WORK/migrate.sh"
  exec_status=0
  sh "$WORK/migrate.sh" "$MODE" || exec_status=$?
  exit "$exec_status"
 fi
fi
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
