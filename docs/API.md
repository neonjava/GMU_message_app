# API

JSON over HTTPS under `/v1`, plus one WebSocket. Send the session token with
every request except registering and signing in:

```
Authorization: Bearer <token>
```

Errors look the same everywhere. `message` is written for the person using the
app.

```json
{ "error": { "code": "conflict", "message": "..." } }
```

| Code              | Status | Code          | Status |
| ----------------- | ------ | ------------- | ------ |
| `invalid`         | 400    | `conflict`    | 409    |
| `unauthenticated` | 401    | `tooLarge`    | 413    |
| `forbidden`       | 403    | `rateLimited` | 429    |
| `notFound`        | 404    | `internal`    | 500    |

## Accounts

| Request                     | Body                                                               |
| --------------------------- | ------------------------------------------------------------------ |
| `POST /v1/auth/register`    | `username`, `password`, `displayName`, `headline`, `colour`        |
| `POST /v1/auth/login`       | `username`, `password`                                             |
| `POST /v1/auth/logout`      |                                                                    |
| `PUT /v1/me`                | `displayName`, `headline`, `about`, `colour`                       |
| `POST /v1/me/password`      | `current`, `next`                                                  |
| `POST /v1/me/delete`        | `password`                                                         |
| `GET /v1/users?q=`          |                                                                    |
| `PUT /v1/users/<id>/block`  | `blocked`                                                          |

## Conversations

| Request                                          | Body                                    |
| ------------------------------------------------ | --------------------------------------- |
| `GET /v1/sync?since=<rev>`                       |                                         |
| `GET /v1/open-groups?q=`                         |                                         |
| `POST /v1/conversations/direct`                  | `userId`                                |
| `POST /v1/conversations/group`                   | `title`, `topic`, `isOpen`, `userIds`   |
| `PUT /v1/conversations/<id>`                     | `title`, `topic`, `isOpen`              |
| `POST /v1/conversations/<id>/join`               |                                         |
| `POST /v1/conversations/<id>/leave`              |                                         |
| `POST /v1/conversations/<id>/members`            | `userIds`                               |
| `PUT /v1/conversations/<id>/members/<userId>`    | `role`: `owner`, `admin` or `member`    |
| `DELETE /v1/conversations/<id>/members/<userId>` |                                         |
| `POST /v1/conversations/<id>/read`               | `seq`                                   |

A sync page holds up to 500 changed messages. While `hasMore` is true, ask again
with the returned `cursor`.

## Messages

| Request                                          | Body                                       |
| ------------------------------------------------ | ------------------------------------------ |
| `GET /v1/conversations/<id>/messages?before=<seq>` |                                          |
| `POST /v1/conversations/<id>/messages`           | `id`, `text`, `replyToId`, `attachmentId`  |
| `PUT /v1/messages/<id>`                          | `text`                                     |
| `DELETE /v1/messages/<id>`                       |                                            |
| `PUT /v1/messages/<id>/reaction`                 | `emoji`, or `null` to take it back         |
| `GET /v1/search?q=`                              |                                            |
| `POST /v1/attachments`                           | The image itself, up to 5 MB               |
| `GET /v1/attachments/<id>`                       |                                            |

The sender chooses the message `id`. Sending the same one again returns the
stored message, so a request can safely be repeated.

## WebSocket

Connect to `/v1/ws` and send the token within 10 seconds:

```json
{ "type": "auth", "token": "<token>" }
```

| From the server       | Meaning                                              |
| --------------------- | ---------------------------------------------------- |
| `ready`               | Signed in. Lists who is online. Sync after this      |
| `message`             | A new message, or a new version of one               |
| `conversation`        | A conversation was added or changed                  |
| `conversationRemoved` | You are no longer part of it                         |
| `receipt`             | How far someone has received and read                |
| `typing`              | Someone is typing                                    |
| `presence`            | Someone came online or left                          |
| `user`                | Someone changed their profile                        |

| From the app | Fields                  |
| ------------ | ----------------------- |
| `typing`     | `conversationId`        |
| `delivered`  | `conversationId`, `seq` |

## Health

`GET /healthz` answers `{"status":"ok"}` without a token.
