# ReluPlantUI

Flutter application for ReluPlant (Boiler Connect): the **Super Admin console** and the **organization application**
(Org Admin, Maintenance Engineer, Operator, Viewer) in one code base. The backend is
[yesuvadian/ReluPlantAPI](https://github.com/yesuvadian/ReluPlantAPI); the architecture and screen inventory are in its
`Flutter-Application-Architecture.md` (feature-first MVVM, Riverpod, go_router, dio, Material 3).

## First-time setup

This repository holds the Dart code (`lib/`, `test/`). Generate the platform folders once with your local Flutter SDK
(it does not overwrite `lib/` or `pubspec.yaml`):

```bash
flutter create . --project-name relu_plant --org com.cogniwatt --platforms=android,ios,web,windows
flutter pub get
flutter analyze
flutter test
```

Commit the generated `android/`, `ios/`, `web/` and `windows/` folders and `pubspec.lock`.

## API endpoint configuration

| File | Committed | Used how |
|---|---|---|
| `.env` | no (local) | `flutter run --dart-define-from-file=.env` - copy `.env.example` and edit |
| `config/development.json`, `staging.json`, `production.json` | yes | `flutter build web --dart-define-from-file=config/production.json` |
| `assets/config/app_config.json` | yes | read at start-up; on a web server replace `assets/assets/config/app_config.json` in the build output to point one build at another API |

Precedence: build-time defines (`.env` / `config/*.json`) > `assets/config/app_config.json` > defaults (`http://localhost:8000`).

| Key (`.env` / `config/*.json`) | Key (`app_config.json`) | Default | Meaning |
|---|---|---|---|
| `APP_ENV` | `environment` | `development` | development, test, staging or production |
| `API_BASE_URL` | `api_base_url` | `http://localhost:8000` | ReluPlantAPI base URL, no `/api/v1`, no trailing slash |
| `API_PREFIX` | `api_prefix` | `/api/v1` | API path prefix |
| `WS_BASE_URL` | `ws_base_url` | from `API_BASE_URL` (`http`->`ws`) | inbox socket base |
| `API_CONNECT_TIMEOUT_SECONDS` | `connect_timeout_seconds` | 10 | |
| `API_RECEIVE_TIMEOUT_SECONDS` | `receive_timeout_seconds` | 30 | |
| `POLL_INTERVAL_SECONDS` | `poll_interval_seconds` | 10 | live values and dashboards are polled |

Nothing here is secret: values are compiled into, or shipped with, the app. Endpoint paths live in `lib/app/endpoints.dart`.

```bash
flutter run -d chrome --dart-define-from-file=.env
flutter run -d emulator-5554 --dart-define-from-file=.env    # set API_BASE_URL=http://10.0.2.2:8000 for the Android emulator
flutter build web --release --dart-define-from-file=config/production.json
```

The web origin must be listed in the backend's `IOT_CORS_ORIGINS`.

## Structure

```text
lib/
  main.dart, bootstrap.dart
  app/            app widget, config, router, session
  design_system/  tokens, theme, components (ChecklistView for the setup checklists)
  core/           errors, result, pagination
  infrastructure/ api (dio client, interceptors), storage, realtime
  shared/         cross-feature models and providers
  features/       authentication, dashboard, equipment, alerts, ..., platform_admin/...
```

Development follows the phases F01-F21 of the architecture document; this commit is F01 (foundation).
