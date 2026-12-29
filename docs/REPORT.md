# GMU Message: project report

![GMU Message](screenshots/banner.webp)

By [neonjava](https://github.com/neonjava), software developer. Live at
<https://gmu-message-app.web.app>

## Summary

GMU Message is a real-time messenger for teams and communities that want to
keep their conversations on their own server. It has a Flutter app for Android
and the web, a server written in Dart, and a package with the protocol both
sides share. The main goals were messages that are never lost or doubled on a
bad connection, and an interface that feels like a finished product.

## Goals

1. Messages arrive at once, and survive a lost connection without duplicates.
2. The app opens with its history even when there is no network.
3. The server runs as a single container without other services.
4. One consistent visual style, in a light and a dark theme, that stays readable
   with large text and on wide windows.
5. Every change is checked automatically before it reaches `main`.

## Technology

| Part     | Choice                          | Reason                                              |
| -------- | ------------------------------- | --------------------------------------------------- |
| App      | Flutter, `provider`             | One code base for Android and web                   |
| Cache    | Hive                            | Works on Android and in browsers                    |
| Server   | Dart, `shelf`                   | Shares models and validation with the app           |
| Storage  | SQLite in WAL mode              | Nothing to install, one folder to back up           |
| Live     | WebSocket                       | The server can push without being asked             |
| Password | Argon2id                        | Recommended by OWASP, expensive to attack           |
| Sign-in  | Firebase Authentication         | Google and email accounts for the live app          |
| Delivery | Docker, GitHub Actions          | The same steps on every machine                     |

How the parts work together is described in [Architecture](ARCHITECTURE.md),
all requests in [API](API.md).

## The app

The pictures show the web version in the built-in demo. The people in it are
invented.

### Welcome

The lens can be dragged over the conversation behind it. On a phone it bends
what it covers, as in the last picture, which was taken on one.

<p>
  <img src="screenshots/welcome-light.webp" width="32%" alt="Welcome screen, light">
  <img src="screenshots/welcome-dark.webp" width="32%" alt="Welcome screen, dark">
</p>

![The lens on a phone](screenshots/lens.webp)

### Chats

People who are online are at the top. When a message arrives, its chat glides to
the top of the list.

<p>
  <img src="screenshots/chats-light.webp" width="32%" alt="Chat list, light">
  <img src="screenshots/chats-dark.webp" width="32%" alt="Chat list, dark">
</p>

### Conversation

Own messages change colour with their position on the screen. Swipe a message to
answer it, tap it twice to love it.

<p>
  <img src="screenshots/chat-light.webp" width="32%" alt="Conversation, light">
  <img src="screenshots/chat-dark.webp" width="32%" alt="Conversation, dark">
</p>

### Reactions and actions

Holding a message lifts it out of the conversation.

<p>
  <img src="screenshots/menu-light.webp" width="32%" alt="Message menu, light">
  <img src="screenshots/menu-dark.webp" width="32%" alt="Message menu, dark">
</p>

### Groups

Photos, answers and reactions in a group, and the page about it.

<p>
  <img src="screenshots/group-light.webp" width="24%" alt="Group conversation, light">
  <img src="screenshots/members-light.webp" width="24%" alt="Members of a group, light">
  <img src="screenshots/group-dark.webp" width="24%" alt="Group conversation, dark">
  <img src="screenshots/members-dark.webp" width="24%" alt="Members of a group, dark">
</p>

### Discover

Open groups that anyone on the server can join.

<p>
  <img src="screenshots/discover-light.webp" width="32%" alt="Discover, light">
  <img src="screenshots/discover-dark.webp" width="32%" alt="Discover, dark">
</p>

### You

Profile and themes. A new theme spreads over the screen from where it was
tapped.

<p>
  <img src="screenshots/you-light.webp" width="32%" alt="Profile and settings, light">
  <img src="screenshots/you-dark.webp" width="32%" alt="Profile and settings, dark">
</p>

### Wide windows

From 840 pixels on, the list and the conversation are side by side.

![Wide window, light](screenshots/desktop-light.webp)

![Wide window, dark](screenshots/desktop-dark.webp)

## Testing

| Package        | Tests | What they cover                                                                         |
| -------------- | ----- | --------------------------------------------------------------------------------------- |
| `gmu_protocol` | 17    | Models, events and validation survive the trip to JSON and back                         |
| `server`       | 48    | Accounts, permissions, chats, images, rate limits and sockets over a real connection     |
| `app`          | 44    | Sync, offline sending, lost replies, all main screens, motion, contrast, very large text |

The app's tests run against the real server code instead of a mock. They can cut
the connection or lose a single reply, which is how the promise "never lost,
never doubled" is checked.

Problems the tests and trial runs found, all fixed:

- A new server started counting changes at 0, which devices read as "never
  synced". Someone who joined early could have missed messages for good.
- The glide of a chat to the top measured itself at a moment Flutter forbids.
- The tab bar's drop slid away when a finger rested between two tabs.
- The refraction was drawn in the wrong place after a blur, so blur and
  refraction became two separate passes.

## Automation

Every pull request runs formatting, static analysis and all tests, builds the
Android and web apps, and starts the container to request a page from it.
Pushing a version tag signs the Android app, publishes it as a GitHub release
and pushes the server image to the GitHub container registry.

## Limits and next steps

- Push notifications, so that messages arrive while the app is closed
- End-to-end encryption
- Voice messages and other files besides images
- An iOS build, which needs a Mac to build and sign
