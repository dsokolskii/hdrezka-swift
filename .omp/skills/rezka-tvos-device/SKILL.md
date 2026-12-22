---
name: rezka-tvos-device
description: Запуск и отладка rezka-player на физическом устройстве Apple TV из Xcode. Используй для запросов на запуск на реальном Apple TV, выбор устройства, подпись и прокси; не используй для симулятора — прокси и окружение там уже настроены в схеме rezka-player.
---

# Запуск на физическом Apple TV

Проект: `hdrezka-swift`, схема `rezka-player`, bundle id `com.isoft.rezka-player`.
Подпись — Automatic, команда `4MHXU239UG` (см. `rezka-player.xcodeproj/project.pbxproj`).
Физическое устройство сейчас не подключено: проверено через `xcrun devicectl list devices` —
в списке только симуляторы и другие устройства. Если устройство не найдено, сообщи
об этом и не предлагай симуляторную команду как замену без явного указания пользователя.

Запуск только из Xcode. Скриптов для установки и запуска нет и не нужно:
Xcode сам собирает, подписывает, ставит и запускает на выбранном destination.
Отдельный `run_tvos_device.sh` был удалён как избыточный.

## Запуск

1. В Xcode открой `rezka-player.xcodeproj`, схема `rezka-player`, Debug.
2. В Run destination выбери физическое Apple TV (не симулятор).
3. Cmd+R.

Подпись Automatic: при первом запуске на новом устройстве Xcode спросит
разрешение на доверие сертификату / обновит профиль разработчика — это
делается в Xcode, команды для этого не нужны. Не отключай подпись и не
меняй `CODE_SIGN_STYLE` в проекте.

## Автовход в Debug

Только в Debug-сборках `AuthorizationViewModel` читает `REZKA_EMAIL` и
`REZKA_PASSWORD` из окружения процесса. Задавай их в окружении запуска
приложения в Xcode (Product → Edit Scheme → Run → Arguments → Environment
Variables), не в файлах проекта и не в схеме: схема лежит в git, учётные
данные в неё не записывать.

## Проверка, что приложение запущено

```sh
xcrun devicectl list devices
xcrun devicectl device info processes --device <id> -s rezka-player
```

## Границы

- Прокси стриминга (`scripts/simulator_proxy.sh`, порт 8642) — только для
  симулятора: `PlayerViewController` включает его лишь при
  `#if targetEnvironment(simulator)` и переменной `REZKA_SIMULATOR_PROXY`.
  На физическом устройстве не запускай и не проверяй. На симуляторе прокси
  поднимает pre-action схемы `rezka-player` (`Start tvOS Simulator Proxy`),
  переменная `REZKA_SIMULATOR_PROXY=1` — в `LaunchAction` схемы.
- Не трогать `build/`, `.tmp/`, `rezka-player-Info.plist`, `*.entitlements`,
  `README.md` (см. `AGENTS.md`).
- Не коммитить без явного запроса.
