# GMU Message

![GMU Message in its light and dark theme](docs/screenshots/banner.webp)

[![CI](https://github.com/neonjava/GMU_message_app/actions/workflows/ci.yml/badge.svg)](https://github.com/neonjava/GMU_message_app/actions/workflows/ci.yml)

**A real-time messenger made of liquid glass.** One Flutter app for Android and
the web, and a server written in Dart that you host yourself in one small
container.

### [Open the live app](https://gmu-message-app.web.app) · [Download for Android](https://github.com/neonjava/GMU_message_app/releases/latest/download/gmu-message.apk)

[Try it](#try-it) · [Firebase](#firebase) · [Run a server](#run-your-own-server) ·
[Architecture](docs/ARCHITECTURE.md) · [API](docs/API.md) ·
[Report with all screens](docs/REPORT.md)

## Features

### Glass that bends light

A shader refracts what is behind each floating pane, down to the colour fringes
at the rim. This is a capture from a phone:

![A glass lens bending the messages behind it](docs/screenshots/lens.webp)

### Movement that follows your finger

<img src="docs/screenshots/swipe.webp" align="right" width="250" alt="Swiping between the pages of the app">

- Drag the tab bar and the pages come along. The drop stretches between tabs,
  and labels change colour exactly at its edge
- A chat glides to the top when a message arrives
- Pictures of people fly from the list into the chat and on to their profile
- A new theme spreads over the screen from where you tapped
- Swipe a message to answer it, tap it twice to love it
- All of it stops if the phone is set to remove animations

<br clear="right">

### Conversations

| Direct chats | Groups with photos | Reactions and actions | Open groups |
| --- | --- | --- | --- |
| <img src="docs/screenshots/neonjava-dark.webp" alt="A direct chat"> | <img src="docs/screenshots/group-dark.webp" alt="A group with a photo"> | <img src="docs/screenshots/menu-dark.webp" alt="Holding a message"> | <img src="docs/screenshots/discover-dark.webp" alt="Open groups to join"> |
| Replies, sent, delivered and read ticks, typing, who is online | Private or open, with owners and admins | React, reply, copy, edit within 15 minutes, delete | Anyone on the server can find and join them |

### Two themes

Soft colour by day, true black by night. Text contrast in both is checked by
tests.

| Chats | Conversation | Group | You |
| --- | --- | --- | --- |
| <img src="docs/screenshots/chats-light.webp" alt="Chats, light"> | <img src="docs/screenshots/chat-light.webp" alt="Conversation, light"> | <img src="docs/screenshots/members-light.webp" alt="Members of a group, light"> | <img src="docs/screenshots/you-light.webp" alt="Profile and settings, light"> |
| <img src="docs/screenshots/chats-dark.webp" alt="Chats, dark"> | <img src="docs/screenshots/chat-dark.webp" alt="Conversation, dark"> | <img src="docs/screenshots/members-dark.webp" alt="Members of a group, dark"> | <img src="docs/screenshots/you-dark.webp" alt="Profile and settings, dark"> |

### At home on wide windows

![The list and a conversation side by side](docs/screenshots/desktop-dark.webp)

### Under the surface

- **Never lost, never doubled.** Messages wait on the device while there is no
  network. Repeating a request cannot create a second copy
- **Opens offline** with everything it has seen before
- **Protected accounts.** Argon2id passwords, encrypted token storage on
  Android, rate limits, blocking, and deleting your account
- **Search** through all your messages, `Ctrl`/`Cmd` + `K` on a keyboard
- **A demo inside the app**, which runs the real server code
- **More than 100 automated tests**, most of them against the real server code

## Try it

In the browser: **<https://gmu-message-app.web.app>**. Sign in with Google or an
email address.

On an Android phone: [download the
APK](https://github.com/neonjava/GMU_message_app/releases/latest/download/gmu-message.apk)
and open it. Android asks you to allow installing from your browser first.
All versions are on the [releases page](https://github.com/neonjava/GMU_message_app/releases).

On your own computer you need [Flutter](https://docs.flutter.dev/get-started/install) 3.47 or newer.

```sh
cd app
flutter run --dart-define=DEMO=true     # on a phone, or add: -d chrome
```

This opens the demo without signing in. The people in it are scripted, but the
app talks to the real server code, which then runs inside the app.

## Run your own server

With Docker:

```sh
(cd app && flutter build web --release --wasm --no-web-resources-cdn --dart-define=FIREBASE=false)   # optional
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

## Firebase

The live app uses two parts of Firebase: **Hosting** for the web app and
**Authentication** for Google and email sign-in. There is no Firebase database.
Someone who signs in gets the demo workspace under their own name, and what
they write there is gone when they leave. For chats between real people, run
your own server and build the app with `--dart-define=FIREBASE=false`.

To set up your own project:

1. Install the tools and sign in.

   ```sh
   npm install -g firebase-tools
   firebase login
   ```

2. Create a project and its apps. Pick an id nobody has taken.

   ```sh
   firebase projects:create my-chat-app
   firebase use my-chat-app
   firebase apps:create WEB "My chat"
   firebase apps:create ANDROID "My chat" -a io.github.neonjava.gmumessage
   ```

3. Print both configurations and copy the values into
   [`app/lib/cloud/firebase_options.dart`](app/lib/cloud/firebase_options.dart).
   They are not secret: they only name the project.

   ```sh
   firebase apps:sdkconfig WEB
   firebase apps:sdkconfig ANDROID
   ```

4. Turn on email sign-in with `firebase deploy --only auth`. For Google, open
   **Authentication → Sign-in method → Google** in the
   [console](https://console.firebase.google.com), enable it and pick a support
   email.

5. For Google on Android, add the fingerprint of the key that signs the app.
   Do it again for the release key.

   ```sh
   keytool -list -v -keystore ~/.android/debug.keystore -storepass android
   firebase apps:android:sha:create <android app id> <SHA-1>
   ```

6. To try Google sign-in with `flutter run -d chrome`, add `localhost` under
   **Authentication → Settings → Authorized domains**.

7. Build and publish.

   ```sh
   (cd app && flutter build web --release --wasm --no-web-resources-cdn)
   firebase deploy --only hosting
   ```

Build with `--dart-define=FIREBASE=false` to leave Firebase out. The container
does that, because the chat server has accounts of its own.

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
`dart tool/create_keystore.dart` and follow what it prints.

## Known limits

- Messages are encrypted on the way to the server, not end to end. Whoever
  runs the server can read them.
- There are no push notifications. New messages arrive while the app is open.
- Glass bends what is behind it only on phones that use Flutter's Impeller
  renderer. Browsers show the same panes with blur alone.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) has the setup, the checks and the way to a
pull request.

## Author

Designed and built by [neonjava](https://github.com/neonjava), software developer.

## Licence

[MIT](LICENSE). The Red Hat typefaces are under the
[SIL Open Font License](app/assets/fonts/OFL.txt).
