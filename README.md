<div align="center">

# Chirkut (চিরকুট)

**Little notes, big conversations.**

A personal messaging app for **1-1 and group chat**, **photos**, **voice clips**, and **WebRTC audio/video calls** — built with Flutter, Firebase (free Spark plan), and Cloudinary.

![Flutter](https://img.shields.io/badge/Flutter-3.50%2B-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.14%2B-0175C2?logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-Auth%20%26%20Firestore-FFCA28?logo=firebase&logoColor=black)
![WebRTC](https://img.shields.io/badge/Calls-WebRTC%20P2P-333333?logo=webrtc&logoColor=white)
![Cloudinary](https://img.shields.io/badge/Media-Cloudinary%20Free-3448C5?logo=cloudinary&logoColor=white)

[Features](#features) • [Tech Stack](#tech-stack) • [Architecture](#architecture) • [Data Model](#data-model) • [Setup](#setup) • [Security Rules](#firestore-security-rules) • [Development](#development)

</div>

---

> **Current Backend Status:** Connected to Chirkut's dedicated Firebase project (`chirkut-51b46` — Auth + Cloud Firestore) with `FirebaseConfig.isConfigured = true`. Chat photos and voice clips upload to the Cloudinary account configured in [`lib/core/config/cloudinary_config.dart`](lib/core/config/cloudinary_config.dart). To point the app at your own backend, follow the [Setup](#setup) steps.

---

## Features

| Area | Capabilities |
| :--- | :--- |
| **Accounts** | Email + password registration (with display name), sign-in, sign-out. User profiles stored in `users/{uid}`. |
| **Presence** | Live green online indicator + `last seen` timestamp (updated on app foreground/background lifecycle events). |
| **User Directory** | Prefix search across user names and emails; tap any person to open or start a 1-1 conversation. |
| **1-1 Chat** | Deterministic conversation ID (`direct_<smallerUid>_<largerUid>`) so both devices always resolve the exact same chat. |
| **Group Chat** | Create groups with custom names and selected members; dedicated group info screen with member presence & creator badge. |
| **Rich Messages** | Text messages, gallery photos (fullscreen viewer with zoom), GIFs (Tenor search), emoji picker, and in-app `.m4a` voice recording with inline playback progress. |
| **Replies & Reactions** | Long-press any message to reply with a quoted preview or react (❤️ 😂 😮 👍 🙏 😢); reactions render as chips on the bubble and toggle per user. |
| **Push Notifications** | FCM registration per device (`users/{uid}.fcmTokens`), local notifications in the foreground, client-side sending via the FCM HTTP v1 API — see [Push notifications](#push-notifications). |
| **Navigation** | Bottom navigation with **Chats** (plus an "Online now" strip), **People** (directory) and **Settings** tabs. |
| **Ticks & Unread** | 1-1 status ticks (`✓` sent → `✓✓` delivered → `✓✓` blue read), date separators, and per-member unread count badges. |
| **Soft Delete** | Long-press your own message to soft-delete it (`"This message was deleted"`). |
| **1-1 Calls** | Peer-to-peer **audio and video** calls via WebRTC + Firestore signaling, incoming call overlay, mute, speaker toggle, camera flip, and call timer. |
| **Group Audio Calls** | Peer-to-peer audio mesh per group (`callRooms/{conversationId}`, capped at 6 participants) with an active `"Call in progress"` banner inside the group chat. |

---

## Tech Stack

| Layer | Technology |
| :--- | :--- |
| **UI & Theme** | Flutter (`material_ui`), Material 3 warm paper/amber palette ([`app_theme.dart`](lib/core/theme/app_theme.dart)) |
| **State Management** | `flutter_riverpod` |
| **Navigation** | `go_router` with auth & setup-gate redirects ([`app_router.dart`](lib/core/router/app_router.dart)) |
| **Backend & Auth** | `firebase_core`, `firebase_auth`, `cloud_firestore` (Spark free plan) |
| **Media Hosting** | Cloudinary unsigned REST uploads via `http` ([`media_upload_service.dart`](lib/core/services/media_upload_service.dart)) |
| **Real-Time Calls** | `flutter_webrtc` with Google public STUN servers + Firestore signaling |
| **Media & Permissions** | `image_picker`, `record`, `audioplayers`, `path_provider`, `permission_handler` |

---

## Architecture

Chirkut follows **feature-first Clean Architecture**, splitting each feature into `domain/` (entities, repository contracts, pure helpers), `data/` (Firebase/Cloudinary/WebRTC implementations), and `presentation/` (Riverpod providers, screens, widgets).

```text
lib/
├── core/
│   ├── config/
│   │   ├── cloudinary_config.dart     # Cloudinary cloud name & unsigned preset
│   │   └── firebase_config.dart       # Firebase initialization gate (isConfigured)
│   ├── constants/app_constants.dart   # STUN ICE servers, group-call cap (6), page size (200)
│   ├── providers/core_providers.dart  # Firebase singletons & media upload service
│   ├── router/app_router.dart         # Routes + setup/auth guards
│   ├── services/media_upload_service.dart
│   ├── theme/app_theme.dart           # Warm paper/amber Material 3 theme
│   ├── utils/formatters.dart          # Chat timestamps, durations, last seen
│   └── widgets/user_avatar.dart       # Avatar image/initials + online dot
├── features/
│   ├── auth/                          # Register, login, logout, setup notice
│   ├── users/                         # Profiles, directory search, lifecycle presence
│   ├── conversations/                 # Chat list, chat room, groups, bubbles, voice player
│   └── calls/                         # 1-1 WebRTC calls, group mesh audio, incoming listener
├── firebase_options.dart              # Android configured (other platforms placeholder)
└── main.dart
```

### How WebRTC Calls Signal via Firestore

```mermaid
sequenceDiagram
    participant Caller
    participant Firestore as "Firestore (calls)"
    participant Callee

    Caller->>Firestore: Create call doc (status: ringing, SDP offer)
    Firestore-->>Callee: IncomingCallListener triggers IncomingCallScreen
    Caller->>Firestore: Write callerCandidates
    Callee->>Firestore: Accept → write SDP answer & status: ongoing
    Callee->>Firestore: Write calleeCandidates
    Caller-->>Callee: Peer-to-peer Audio/Video stream (via STUN)
    Caller->>Firestore: Hang up → status: ended
```

---

## Data Model

### Cloud Firestore Schema

```text
users/{uid}
  name, nameLower, email, emailLower, photoUrl (nullable),
  isOnline, lastSeen, createdAt

conversations/{conversationId}
  type: "direct" | "group"
  name                                  # groups only
  memberIds: [uid, ...]
  lastMessage, lastMessageType, lastSenderId, lastMessageAt
  unreadCounts: { uid: count, ... }
  createdBy, createdAt

  └── messages/{messageId}
        senderId, senderName
        type: "text" | "image" | "voice"
        text, mediaUrl, durationMs (voice)
        status: "sent" | "delivered" | "read"
        readBy: [uid, ...]
        isDeleted, createdAt

calls/{callId}                          # 1-1 audio/video calls
  callerId, callerName, calleeId, calleeName, conversationId
  kind: "audio" | "video"
  status: "ringing" | "ongoing" | "ended" | "declined"
  offer: { type, sdp }, answer: { type, sdp }, createdAt, endedAt
  ├── callerCandidates/{id}             # { candidate, sdpMid, sdpMLineIndex }
  └── calleeCandidates/{id}             # { candidate, sdpMid, sdpMLineIndex }

callRooms/{conversationId}              # group audio calls (1 active room per group)
  conversationId, hostId, status: "active" | "ended"
  participants: [uid, ...], createdAt
  └── signals/{id}                      # { from, to, kind, description | candidate, createdAt }
```

> Direct conversation IDs are generated deterministically via `directConversationId(uidA, uidB)` in [`chat_helpers.dart`](lib/features/conversations/domain/chat_helpers.dart).

### Media Uploads (Cloudinary)

New Firebase projects require the paid **Blaze** plan to provision Firebase Storage, so Chirkut hosts photos and `.m4a` voice clips on **Cloudinary's free plan** using an **unsigned upload preset** (no API secret ships in the client):

- **Endpoint:** `POST https://api.cloudinary.com/v1_1/<cloudName>/auto/upload`
- **Form fields:** `file`, `upload_preset`, `folder` (`chat_media/{conversationId}`)
- **Stored value:** `secure_url` saved directly to Firestore `mediaUrl`

---

## Setup

### 1. Prerequisites

- **Flutter SDK** `3.50+` (Dart `3.14+`)
- **Android SDK** (compileSdk `36`, minSdk `24`, Java `17`)
- A **Firebase** project (free Spark plan) and a **Cloudinary** account (free plan)

### 2. Firebase Configuration

> Use a dedicated Firebase project for Chirkut — do not share it with another app.

1. Create a project at [console.firebase.google.com](https://console.firebase.google.com).
2. Enable **Authentication → Sign-in method → Email/Password**.
3. Create a **Cloud Firestore** database in production mode and publish the [Security Rules](#firestore-security-rules) below.
4. Register an Android app with package name **`com.chirkut.chirkut`**, download `google-services.json`, and place it in `android/app/`.
5. Generate `lib/firebase_options.dart`:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
6. Ensure `FirebaseConfig.isConfigured = true` in [`lib/core/config/firebase_config.dart`](lib/core/config/firebase_config.dart).

### 3. Cloudinary Configuration

1. Sign up at [cloudinary.com](https://cloudinary.com) and copy your **Cloud Name** from the dashboard.
2. Go to **Settings → Upload → Upload presets → Add upload preset**, set **Signing Mode** to **Unsigned**, and save.
3. Update `cloudName` and `uploadPreset` in [`lib/core/config/cloudinary_config.dart`](lib/core/config/cloudinary_config.dart).

### 4. Build & Run

```bash
flutter pub get
flutter run
```

To build release split APKs for Android:

```bash
flutter build apk --split-per-abi
```

Output APKs are written to `build/app/outputs/flutter-apk/`.

---

## Firestore Security Rules

Paste these rules into **Firebase Console → Firestore Database → Rules** and publish:

<details open>
<summary><strong>View Firestore Rules (<code>rules_version = '2'</code>)</strong></summary>

```javascript
rules_version = '2';

service cloud.firestore {
  match /databases/{database}/documents {

    function signedIn() {
      return request.auth != null;
    }

    function isMember(conversationId) {
      return signedIn() &&
        request.auth.uid in
          get(/databases/$(database)/documents/conversations/$(conversationId)).data.memberIds;
    }

    // Profiles: any signed-in user can read the directory;
    // only the owner can create or update their own profile.
    match /users/{uid} {
      allow read: if signedIn();
      allow create, update: if signedIn() && request.auth.uid == uid;
      allow delete: if false;
    }

    match /conversations/{conversationId} {
      allow create: if signedIn() &&
        request.auth.uid in request.resource.data.memberIds;
      allow get: if signedIn() &&
        (resource == null || request.auth.uid in resource.data.memberIds);
      allow list, update: if signedIn() &&
        request.auth.uid in resource.data.memberIds;
      allow delete: if false;

      match /messages/{messageId} {
        allow read, create: if isMember(conversationId);
        // Member-wide updates allow recipients to update delivery/read ticks
        // and senders to soft-delete their own messages.
        allow update: if isMember(conversationId);
        allow delete: if false;
      }
    }

    match /calls/{callId} {
      allow create: if signedIn() &&
        request.auth.uid == request.resource.data.callerId;
      allow read, update: if signedIn() &&
        (request.auth.uid == resource.data.callerId ||
         request.auth.uid == resource.data.calleeId);
      allow delete: if false;

      match /{candidates=**} {
        allow read, create: if signedIn();
        allow update, delete: if false;
      }
    }

    match /callRooms/{conversationId} {
      allow read, create, update: if isMember(conversationId);
      allow delete: if false;

      match /signals/{signalId} {
        allow read, create: if isMember(conversationId);
        allow update: if false;
        allow delete: if isMember(conversationId);
      }
    }
  }
}
```

</details>

---

## Push notifications

Chirkut uses FCM for message notifications, without any paid backend:

- **Receiving** works out of the box. On login the app asks for the
  notification permission, registers the device with FCM, and stores the
  registration id on `users/{uid}.fcmTokens`. Foreground messages pop up
  as local notifications; background/terminated delivery is handled by
  FCM itself. Logging out removes the device's id again.
- **Sending** is done by the *sender's app* after a message is saved,
  through the FCM HTTP v1 API. That API needs a service-account key —
  and this repo is public, so the key must **never** be committed.
  Sending activates only when the key file exists locally:

  1. Firebase Console → project `chirkut-51b46` → Project settings →
     Service accounts → **Generate new private key** (downloads a JSON).
  2. Save that file as `assets/fcm_service_account.json` in this repo
     (it is already in `.gitignore` — check `git status` stays clean).
  3. Rebuild the app. No code or pubspec change is needed: the whole
     `assets/` folder is bundled, and `PushService` loads the key at
     runtime and skips sending silently when the file is absent.
     `assets/fcm_service_account.example.json` shows the expected shape.

  Without the key, everything else — including receiving pushes sent
  from a build that has one — works exactly the same.

**GIF search** uses the free Tenor API. Paste a key into
`lib/core/config/gif_config.dart` (`tenorApiKey`); while it is empty,
the GIF picker shows a short note instead of results.

---

## Known Limitations

- **Client-sent push:** Notification *sending* happens from the sender's app (see [Push notifications](#push-notifications)) rather than a server, so it only runs while the sender's app is alive, and only from builds that carry the service-account key. Incoming calls still only ring while the app is open.
- **Group audio calls cap at 6 participants:** Group calls use a P2P WebRTC mesh (`O(n²)` peer connections); scaling beyond ~6 participants requires an SFU (e.g., LiveKit).
- **STUN only (no TURN relay):** Calls use Google's public STUN servers (`stun.l.google.com:19302`). Strict symmetric NATs on some carrier or corporate networks may require a TURN server.
- **Public Cloudinary URLs:** Unsigned uploads return public `secure_url` links, and soft-deleting a message does not delete the media file from Cloudinary.
- **Best-effort presence:** Force-killing the app may leave `isOnline: true` until the next session; `lastSeen` acts as the fallback indicator.
- **Prefix-only directory search:** Firestore range queries match prefixes (`"san"` finds `"Santo"`, `"anto"` does not).

---

## Development

```bash
flutter pub get
flutter analyze   # No issues found!
flutter test      # 38 unit tests (models, chat helpers, formatters, Cloudinary service)
```

### Test Suite Overview

| Test File | Coverage |
| :--- | :--- |
| [`test/chat_helpers_test.dart`](test/chat_helpers_test.dart) | Deterministic 1-1 IDs, unread count math, message preview formatting |
| [`test/formatters_test.dart`](test/formatters_test.dart) | Chat list timestamps, date separators, voice durations, last-seen strings |
| [`test/media_upload_service_test.dart`](test/media_upload_service_test.dart) | Cloudinary config, upload response parsing, HTTP/payload error handling |
| [`test/model_round_trips_test.dart`](test/model_round_trips_test.dart) | Firestore serialization round-trips (`UserProfile`, `Conversation`, `Message`, `CallSession`, `CallRoom`) |
#   c h i r k u t  
 