# ⚡ NEXUS-AND

[![Официальный сайт](https://img.shields.io/badge/NEXUS--AND-Официальный_сайт-8B5CF6?style=for-the-badge)](https://andreyrom9595.github.io/NEXUS-AND/)\n

**Твой роутер. Твои правила.**

Современный центр управления сетью, VPN и подключёнными устройствами для OpenWrt.

**NEXUS-AND Stable — актуальная версия для каждой поддерживаемой модели**

## 🚀 Возможности

- Переработанный современный интерфейс.
- Светлая, тёмная и автоматическая темы.
- Главная панель мониторинга роутера.
- Графики сетевого трафика в реальном времени.
- Мониторинг CPU, RAM и температуры.
- Мониторинг Wi-Fi и LAN-устройств.
- Блокировка и разблокировка устройств.
- Сохранение блокировок после перезагрузки.
- Поддержка программного ускорения трафика.
- Управление VPN, URLTest и Fallback.

## 📦 Установка одной командой

Подключитесь к роутеру через SSH и выполните:

```sh
wget -O /tmp/nexusand-install.sh https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/main/install.sh && sh /tmp/nexusand-install.sh
```

Установщик автоматически выбирает стабильный канал по модели роутера:

- **Другие модели MediaTek Filogic** — отдельный канал `filogic-stable` для OpenWrt 25.12.x от .4, `aarch64_cortex-a53`, apk `aarch64`. Совместимость с конкретной платой требует проверки. На устройстве с другим VPN установка остановится. Запас места для чистой установки с ядром — 48 МиБ плюс место для зависимостей.
- **Cudy WBR3000UAX v1 (ubootmod)** — `cudy-stable`, OpenWrt 25.12.x с 25.12.4. Для следующей серии нужен подписанный релиз с соответствующим `openwrt_series`.
- **Xiaomi BE7000** — `be7000-stable`, QWRT be7000-qwrt-beta5.4-mini, ревизия r0+4333-7b816228379, apk aarch64. Можно установить NEXUS-AND с нуля при наличии Forkop 2.0.0, его конфигурации и sing-box-forkop 1.14.4-r1. При необходимости установщик добавит nexusand 0.0.0. Для другой сборки QWRT нужны совпадающие build, revision и серия в подписанном релизе. Установка на заводскую прошивку Xiaomi не поддерживается.

Сохраните резервную копию настроек вне роутера. Проверяйте совместимость до установки, особенно после обновления OpenWrt. Новые сценарии проверены в симуляции. Установщик меняет пакеты приложения, саму ОС не прошивает. Основной скрипт закрепляет хеши установщиков. Версия приложения выбирается из подписанного Stable для модели.

Для определения платформы без загрузки пакетов добавьте `--info`. Для проверки без установки добавьте `--check` после `sh /tmp/nexusand-install.sh`. Если уже на первом шаге wget выдаёт ошибку сертификата из-за DNS, при наличии curl можно проверить установку так

```sh
(d=$(mktemp -d /tmp/nx.XXXXXX) || exit 1; trap 'rm -rf "$d"' EXIT; curl -q -4 -fsS --noproxy '*' --connect-timeout 5 --max-time 30 --resolve raw.githubusercontent.com:443:185.199.108.133 -o "$d/setup" https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/main/install.sh && sh -n "$d/setup" && sh "$d/setup" --check)
```

После успешной проверки замените `--check` на `--install`. Не отключайте проверку TLS.

[Скачать готовые APK](https://github.com/Andreyrom9595/NEXUS-AND/releases)

## 🛠 Что было доработано

- Новый дизайн и оформление интерфейса.
- Панель мониторинга роутера.
- Мониторинг подключённых устройств.
- Управление доступом устройств к сети.
- Блокировка устройств без отключения программного ускорения.
- Оптимизация интерфейса.
- Автоматический установщик.

## 🤝 Основа проекта

NEXUS-AND создан на основе открытого проекта **Forkop** разработчика ushan0v.

Большая благодарность оригинальному разработчику за проделанную работу.

- [Оригинальный проект Forkop](https://github.com/ushan0v/forkop)
- [Ядро sing-box-forkop](https://github.com/ushan0v/sing-box-forkop)
- [Разработчик NEXUS-AND](https://github.com/Andreyrom9595)

## 🔮 Дальнейшее развитие

- Индивидуальное назначение VPN каждому устройству.
- Пользовательские имена и иконки устройств.
- Мониторинг скорости отдельных устройств.
- Карта домашней сети.
- Встроенный центр обновлений.
- Расширенная статистика трафика.
- Интеллектуальный выбор VPN-серверов.
- Поддержка дополнительных роутеров.

## 💜 Поддержать разработку

NEXUS-AND — бесплатный проект с открытым исходным кодом.

Добровольные пожертвования помогут дальнейшему развитию проекта, выпуску обновлений и тестированию новых функций.

**[💜 Поддержать через ЮMoney](https://yoomoney.ru/to/410015056747358)**

Кошелёк: 410015056747358

Также вы можете поддержать проект, поставив ⭐ на GitHub.

[Предложить новую функцию или сообщить об ошибке](https://github.com/Andreyrom9595/NEXUS-AND/issues)

## 📄 Лицензия

GPL-2.0-or-later.

Оригинальное авторство и лицензия Forkop сохранены.

**NEXUS-AND — Andreyrom9595, 2026.**
## Automatic installation

Run on OpenWrt via SSH:

```sh
wget -O /tmp/nexusand-install.sh https://raw.githubusercontent.com/Andreyrom9595/NEXUS-AND/main/install.sh && sh /tmp/nexusand-install.sh
```

The installer selects the device-specific stable channel. Cudy WBR3000UAX v1 (ubootmod): OpenWrt 25.12.4 or later within 25.12.x. Xiaomi BE7000: matching signed QWRT build and revision, configured Forkop 2.0.0 and sing-box-forkop 1.14.4-r1 required. A previous LuCI installation is optional. Use `--check` to check without installing.

## 💜 Поддержать разработку

NEXUS-AND — бесплатный проект с открытым исходным кодом.

Ваша поддержка поможет развитию проекта, выпуску обновлений, созданию новых функций и тестированию роутеров.

[![Поддержать разработку](https://img.shields.io/badge/ЮMoney-Поддержать-8B3FFD?style=for-the-badge)](https://yoomoney.ru/to/410015056747358)

Спасибо за поддержку проекта!

## 💬 Обратная связь и ваши идеи

Есть идеи по улучшению NEXUS-AND? Хотите предложить новую функцию, доработку интерфейса или сообщить об ошибке?

Присылайте свои предложения напрямую разработчику в Telegram.

[![Telegram](https://img.shields.io/badge/Telegram-Androm9519-26A5E4?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/Androm9519)

Каждая идея важна! Давайте развивать NEXUS-AND вместе!
