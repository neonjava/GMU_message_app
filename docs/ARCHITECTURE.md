# Architecture

Three Dart packages. The app and the server share one set of models, so a
change to the protocol that one side forgets does not compile.

```mermaid
flowchart LR
  subgraph App["app (Flutter)"]
    UI[Screens] --> Store[ChatStore]
    Store --> Cache[(Hive cache<br>and outbox)]
    Store --> Client[ApiClient]
  end
  subgraph Server["server (Dart)"]
    Routes[Routes and limits] --> Chats[Accounts, Chats]
    Chats --> DB[(SQLite)]
    Chats --> Files[(Photos)]
    Chats --> Hub[Hub]
  end
  Client -- HTTPS --> Routes
  Hub -- WebSocket --> Store
```

## Two numbers keep everything in order

**`seq`** is the position of a message inside its conversation. It never
changes. History, unread counts and read receipts are all expressed with it: "I
have read up to 41" is one number, however many messages that covers.

**`rev`** is a server-wide counter that moves on with every change to any
message. An edited message keeps its `seq` and gets a new `rev`. A device stores
the highest `rev` it has seen and asks for everything after it, which brings new
messages, edits, reactions and deletions in one go.

## Sending without duplicates

The network can fail after the server stored a message and before the app hears
about it. So the app picks the message id itself and writes the message to the
outbox on the device first. It repeats the request until there is an answer. If
the server already has that id, it returns the stored message.

```mermaid
sequenceDiagram
  participant A as Asha's phone
  participant S as Server
  participant R as Ravi's phone
  A->>A: Save to outbox, show with a clock
  A->>S: POST message (id chosen by A)
  S-->>A: Reply is lost
  A->>S: Same POST again
  S-->>A: Stored message, seq 42
  S->>R: message event
  R->>S: delivered, seq 42
  S->>A: receipt event
```

## Coming back online

1. The socket opens and sends its token as the first frame. Tokens are kept out
   of the URL because URLs end up in proxy logs.
2. The server answers `ready`.
3. Only then does the app call `GET /v1/sync?since=<rev>`. Anything that happens
   during the call arrives over the socket, so there is no gap in between.
4. The outbox is sent, in order.

If the socket drops, the app waits one second, then longer, up to 30 seconds,
with some randomness so that devices do not all return at the same moment.

## The server

One process with SQLite in WAL mode. That suits a team or a community and keeps
running it simple: one container, one volume to back up. The cost is that it
cannot be spread over several machines. That would need another database and a
message broker behind `Hub`.

Password hashing takes a lot of memory and time on purpose, so it runs in its
own isolate and does not hold up messages.

## Security

- Passwords are hashed with Argon2id (19 MiB, two passes). The cost is stored
  with each hash and can be raised later.
- Session tokens are stored only as hashes and expire after 60 unused days. On
  Android the app keeps its token in encrypted storage.
- Signing in, writing and uploading have separate rate limits.
- An image is accepted by its content, not by its name or declared type.
- Every query for messages goes through the membership of the person asking. In
  private groups, new members see only what was sent after they joined.
- Not included: end-to-end encryption. Whoever runs the server can read messages.

## The app

`Session` knows who is signed in. `ChatStore` holds the conversations of that
person and is the only place that changes them. Widgets listen with `provider`.

`Backend` is the seam between the app and the network. `ServerBackend` talks to
a real server. `DemoBackend` hands the same requests to a server object inside
the app with an in-memory database, so the demo exercises the real code. The
tests use the same seam to cut the connection or lose a reply on purpose.

### Cloud accounts

`CloudAccounts` is sign-in with Google or an email address, through Firebase
Authentication. It is separate from accounts on a chat server, which does not
know about Firebase. After signing in, `Session` starts the demo workspace
under that person's name. If Firebase cannot be reached, the app starts without
these buttons and everything else works.

### Glass

`Glass` draws a pane in two passes: the first blurs what is behind it, the
second runs [`lens.frag`](../app/shaders/lens.frag), which bends the picture
towards the edge like thick glass. Impeller supports this. Other renderers skip
the second pass. `GlassPanel` looks alike without reading the backdrop and is
used on anything that only covers the wallpaper, which keeps scrolling cheap.

Browsers without a graphics card cannot blur that fast. `Smoothness` watches
the frame times on the web, and after a run of slow frames all glass turns to
plain frosted panes. Phone browsers start with those, and draw at most two
pixels per point. The wallpaper is drawn once and kept as a picture, because
browsers paint the whole window again on every frame.

### Motion

[`motion.dart`](../app/lib/widgets/motion.dart) has the few movements the app
uses everywhere. Each one shows a change: a chat glides up when a message
arrives, a picture flies from the list into the chat, the tab bar's drop follows
your finger. With "remove animations" turned on in the system, they stop.
