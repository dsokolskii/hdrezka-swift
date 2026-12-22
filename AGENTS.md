# hdrezka-swift

Клиент hdrezka для tvOS и macOS. SwiftUI, Swift 5.0, deployment target 26.0
(tvOS и macOS). iOS и watchOS не поддерживаются: в `iOS/` лежат только иконки.

## Сборка и проверка

Тестов нет, проверка — сборка. Основная схема `rezka-player` (вместе с
расширением `TopShelf`).

```sh
xcodebuild -project rezka-player.xcodeproj -scheme rezka-player \
  -destination 'generic/platform=tvOS Simulator' build
xcodebuild -project rezka-player.xcodeproj -scheme rezka-player \
  -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

- Собирать обе платформы после правок в `Shared/` и `tvOS/`: часть файлов из
  `tvOS/` компилируется и на macOS.
- Запуск — из Xcode: `rezka-player` scheme, Cmd+R на выбранном устройстве
  (симулятор или физический Apple TV). Прокси для стриминга на симуляторе
  поднимается pre-action'ом схемы (`scripts/simulator_proxy.sh start`),
  переменные окружения — в `LaunchAction` схемы.
- Вход без набора с пульта (только Debug): задать `REZKA_EMAIL` и
  `REZKA_PASSWORD` в окружении запуска приложения в Xcode. Учётные данные не
  записывать в файлы и схемы: схема лежит в git.

## Структура

- `Shared/` — общий код:
  - `Api/Rezka/` — `RezkaHTTPClient`, API по доменам (`RezkaMediaApi`,
    `RezkaNavigationApi`, `RezkaBookmarksApi`, `RezkaAuthorizationService`),
    парсеры `Responses/` (SwiftSoup), хост и `URLSession` в `ConstantsApi.swift`
    (хост переопределяется ключом `rezka.api.host` в `UserDefaults`).
  - `App/` — `AppContainer` (зависимости и фабрики вьюмоделей), репозитории,
    `AppButton.swift`, `AppChrome.swift`, вход и настройки сайта.
  - `Media/` — модели, вьюмодели, меню и алерты экрана тайтла, `MediaGrid`.
  - `Stores/Cache/` — кэш в памяти и на диске.
- `tvOS/` — интерфейс TV: `Media/`, `Player/` (AVKit), `TopShelf/`, `App/`.
  Здесь же общие с macOS закладки, история, `Stores/DataStore.swift`.
- `macOS/` — интерфейс Mac (`Mac*View.swift`) и загрузки
  (`MacMediaDownload`, `MacHLSDownloader`, `MacDownloadFiles`).
- `scripts/` — запуск симулятора и прокси стриминга (порт 8642).

Новый `.swift`-файл нужно вручную добавить в `rezka-player.xcodeproj`
(группа, ссылка, Sources нужных таргетов): синхронизируемых папок нет.
Зависимости только через SwiftPM (`swift-collections`, `SwiftSoup`);
новые пакеты — по запросу.

## UI

- Кнопки и меню — через `.appButton(.primary / .secondary, size:, shape:)`.
  Свой `ButtonStyle`, `tint` и обводки не добавлять. Опасное действие —
  `Button(role: .destructive)`.
- Своё стекло (`glassEffect`) не использовать. Фон панелей —
  `.appSurface(cornerRadius:)` или `AppPanel`, загрузка — `LoadingPanel`.
- Фокус на tvOS — системный (`hoverEffect`), без своих scale и теней.
- Системные компоненты вместо самодельных: `NavigationSplitView`,
  `.searchable`, `Menu`.
- Повторы между платформами выносить в `Shared/`; раздельной оставлять
  только раскладку.
- Тексты интерфейса — на русском.

## Инварианты

- TLS-сертификаты проверяет система; не отключать.
- Тела POST-запросов кодировать через `URLRequest.setFormBody`.
- HTTP-запросы API выполнять через `RezkaHTTPClient`.
- Историю просмотра читать и писать только через `WatchHistoryStore.shared`.
- Переход к тайтлу на tvOS — `NavigationLink(value: DetailRoute(...))`;
  не создавать вьюмодель экрана внутри `label` или `destination` списка.
- В асинхронных загрузках отбрасывать устаревшие ответы (см. `generation`
  в `MediaContentViewModel`).

## Правила

- `build/`, `.tmp/`, `AppIcon.icon/`, `*.entitlements`,
  `rezka-player-Info.plist` и `README.md` не трогать.
- Не коммитить и не делать `reset --hard`/`stash` без явного запроса.
  Рабочее дерево часто грязное: чужие правки не сносить.
- Новые `print` только под `#if DEBUG`; заглушки не оставлять.
- Новые комментарии и коммиты — на английском. Существующие русские
  комментарии без необходимости не переписывать.
