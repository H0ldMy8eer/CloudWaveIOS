# CloudWave iOS

Нативный iOS-клиент CloudWave: SwiftUI, дизайн-язык Liquid Glass (iOS 26), тот же
Spring Boot-бекенд, что у веб-версии и Android-клиента.

Подробный план разработки — в основном репозитории: `CloudWave/docs/IOS_PLAN.md`.

## Что нужно для сборки

| | Версия | Примечание |
|---|---|---|
| macOS | 15.6+ | на этой машине 15.7.4 |
| **Xcode** | **26.3** | последняя версия, совместимая с Sequoia; Xcode 26.4+ требует macOS Tahoe 26.2 |
| iOS SDK | 26 | входит в Xcode 26.3 |
| XcodeGen | 2.46+ | `brew install xcodegen` |

Xcode 26.3 скачивается с [developer.apple.com/download/all](https://developer.apple.com/download/all)
(нужен вход под Apple ID, бесплатной учётной записи достаточно). App Store предложит
26.6, которая на Sequoia не встанет.

## Быстрый старт

```bash
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
xcodegen generate
open CloudWave.xcodeproj
```

В Xcode: выбрать команду разработчика в *Signing & Capabilities* и запустить на
симуляторе iPhone 17 Pro.

`.xcodeproj` не хранится в git — он всегда генерируется из `project.yml`.
После добавления новых файлов достаточно снова выполнить `xcodegen generate`.

## Конфигурация

Адрес бекенда и гостевые креды приходят из xcconfig в `Info.plist`, а оттуда
читаются через `AppConfig`.

| Конфигурация | Адрес бекенда |
|---|---|
| Debug (симулятор) | `http://localhost:8080` |
| Debug (устройство) | `http://192.168.0.180:8080` — задаётся в `Config/Debug.xcconfig` |
| Release | `https://cloudwave.example.com` — заменить после деплоя |

`Config/Secrets.xcconfig` в `.gitignore`. Если `GUEST_EMAIL`/`GUEST_PASSWORD` пусты,
кнопка «Слушать как гость» на экране входа не показывается — та же логика, что
в Android-клиенте.

## Проверка без Xcode

Пока Xcode не установлен, часть кода всё равно проверяется имеющимися
Command Line Tools.

```bash
./Tools/run-logic-tests.sh
```

Собирает временный SwiftPM-пакет из файлов без iOS-зависимостей и прогоняет на нём
Swift Testing (сейчас 25 тестов: очередь воспроизведения и группировка каталога).

```bash
./Tools/typecheck.sh CloudWave/Core/Networking/*.swift
```

Проверка типов под Swift 6 для кода без UIKit/AVFoundation/Liquid Glass.

## Структура

```
CloudWave/
├── App/            точка входа, сборка сервисов, корневая навигация
├── Core/
│   ├── Networking/ APIClient, эндпоинты, DTO
│   ├── Auth/       Keychain, токен с тихим релогином, состояние сессии
│   ├── Catalog/    каталог, лайки, история, плейлисты
│   ├── Images/     кэш обложек с даунсэмплингом, палитра для фона плеера
│   ├── Player/     очередь, AVPlayer, аудиосессия, экран блокировки
│   └── Utils/
├── DesignSystem/   движение, отступы, тема, общие компоненты
└── Features/       экраны по разделам
```

## Особенности, продиктованные бекендом

- **Стрим требует авторизации.** `/api/stream/{id}` закрыт, поэтому заголовок
  `Authorization` уходит в `AVURLAsset` через `AVURLAssetHTTPHeaderFieldsKey`.
  Range-запросы при этом сохраняются, перемотка работает.
- **Обложки и аватары открыты** (`permitAll`) — грузятся без токена.
- **JWT живёт 24 часа, refresh-эндпоинта нет.** При 401 клиент один раз молча
  входит заново по кредам из Keychain и повторяет запрос.
- **Треки плейлиста приходят без обложек** (`PlaylistService.trackToDto` жёстко
  ставит `coverUrl: null`), поэтому они достраиваются из каталога.
- **Релизов как сущности нет** — альбомы и EP собираются на клиенте
  группировкой по `album` + `artist`, как в вебе и Android.
- **Историю пишет сам бекенд** при запросе стрима; клиенту слать ничего не нужно.

## Что ещё не сделано

- Проект ни разу не собирался: на машине нет Xcode. Первая сборка наверняка
  потребует правок в коде, использующем iOS-26 API.
- Интерактивное перетаскивание полноэкранного плеера (сейчас — зум-переход).
- Кэш каталога в SwiftData, офлайн-режим, виджет, iPad-раскладка.
- Удаление и переименование плейлистов — нужны эндпоинты на бекенде.
