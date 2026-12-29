# Contributing

## Set up

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.47 or newer.

```sh
cd app
flutter pub get
flutter run -d chrome
```

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how the parts fit
together, and [docs/API.md](docs/API.md) what the app and the server say to
each other.

## Make a change

1. Branch from `main`, for example `feat/voice-notes` or `fix/lost-draft`.
2. Add a test that fails without your change.
3. Run the checks in each part you touched.

   | Part | Checks |
   | --- | --- |
   | `app` | `dart format lib test`, `flutter analyze`, `flutter test` |
   | `server`, `packages/gmu_protocol` | `dart format .`, `dart analyze`, `dart test` |

4. Write commit messages like `fix(app): keep the draft when a chat closes`.
5. Open a pull request. It is merged once every check is green.

A change to how anything looks needs a screenshot in both themes.
