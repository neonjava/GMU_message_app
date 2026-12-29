# GMU Message

[![CI](https://github.com/neonjava/GMU_message_app/actions/workflows/ci.yml/badge.svg)](https://github.com/neonjava/GMU_message_app/actions/workflows/ci.yml)

A real-time messenger with a liquid glass interface. The app is written in
Flutter and runs on Android and the web. The server is written in Dart and
runs as one small container that you host yourself.

<p>
  <img src="docs/screenshots/chat-light.webp" width="24%" alt="A conversation in the light theme">
  <img src="docs/screenshots/chats-light.webp" width="24%" alt="The list of chats">
  <img src="docs/screenshots/group-dark.webp" width="24%" alt="A group with a photo in the dark theme">
  <img src="docs/screenshots/menu-dark.webp" width="24%" alt="Reacting to a message">
</p>

![The app in a wide window](docs/screenshots/desktop-dark.webp)

More pictures are in the [project report](docs/REPORT.md).

## What it does

- Direct chats, private groups and open groups anyone on the server can join
- Replies, reactions, photos, editing within 15 minutes, and deleting
- Sent, delivered and read ticks, typing indicators and who is online
- Works offline: old messages stay readable, new ones are sent later, once
- Search through all your messages, blocking, and deleting your account
- A light and a dark theme, large text, and reduced motion
- A demo inside the app that needs no account and no server

## Try it

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.47 or newer.

```sh
cd app
flutter run            # on a phone, or add: -d chrome
```

Choose **Try it without an account**. The people in the demo are scripted, but
the app talks to the real server code, which then runs inside the app.

## Run your own server

With Docker:

```sh
(cd app && flutter build web --release --no-web-resources-cdn)   # optional
docker compose up --build
```

The server listens on <http://localhost:8080>. If you built the web app first,
it is served there too. Without Docker:

```sh
cd server
dart run bin/server.dart
```

| Variable      | Default | Meaning                                                    |
| ------------- | ------- | ---------------------------------------------------------- |
| `PORT`        | `8080`  | Port to listen on                                          |
| `DATA_DIR`    | `data`  | Where the database and photos are kept                     |
| `WEB_ROOT`    | none    | Folder with the built web app, if it should be served      |
| `TRUST_PROXY` | `false` | Set to `true` behind a reverse proxy that sets the address |

Put a reverse proxy with HTTPS in front of it before using it over the
internet. The app refuses unencrypted connections to public addresses.

## Layout of the repository

| Folder                                           | Contents                                          |
| ------------------------------------------------ | ------------------------------------------------- |
| [`app`](app)                                     | The Flutter app                                   |
| [`server`](server)                               | HTTP and WebSocket server, SQLite storage         |
| [`packages/gmu_protocol`](packages/gmu_protocol) | Models, events and limits that both sides share   |
| [`docs`](docs)                                   | [Architecture](docs/ARCHITECTURE.md), [API](docs/API.md), [report](docs/REPORT.md) |

## Development

```sh
dart test                                       # in packages/gmu_protocol and server
flutter test                                    # in app
```

Work happens on branches and reaches `main` through pull requests. CI checks
formatting, analysis and tests of all three packages, builds the Android and
web apps, and starts the container.

To release, set the version in `app/pubspec.yaml` and push a matching tag such
as `v1.0.0`. The first release needs a signing key: run
`tool/create_keystore.sh` and follow what it prints.

## Known limits

- Messages are encrypted on the way to the server, not end to end. Whoever
  runs the server can read them.
- There are no push notifications. New messages arrive while the app is open.
- Glass bends what is behind it only on phones that use Flutter's Impeller
  renderer. Browsers show the same panes with blur alone.

## Licence

[MIT](LICENSE). The Red Hat typefaces are under the
[SIL Open Font License](app/assets/fonts/OFL.txt).
