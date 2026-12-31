# ForkCast app

The Flutter app for ForkCast, a daily assistant for ASU students. It is an
independent student project, not affiliated with ASU.

## Run it

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install).

```sh
flutter pub get
flutter run -d chrome     # preview in a browser
flutter run               # on a connected phone or emulator
```

With no settings, the app runs on a built-in mock backend: sample data for
Monday, January 11, 2027, starting at 10:40 am. Google sign-in is simulated and
no student data is sent anywhere. (In a browser, Flutter and the sign-in plugin
still download their own scripts from Google.) Changes last until the app
restarts.

## Settings

Pass these with `--dart-define=NAME=value`:

| Name | Purpose |
|---|---|
| `API_BASE_URL` | Go API, for example `https://host/api/v1`. Turns the mock off. |
| `GOOGLE_SERVER_CLIENT_ID` | OAuth web client ID, the same value as the API's `GOOGLE_CLIENT_ID` |
| `MOCK_ROLE` | `admin` to try correcting dining hours on the mock |

## Test

```sh
flutter analyze
flutter test
```

## Layout

| Folder | Contents |
|---|---|
| `lib/core` | Settings, Arizona time, repeat rules |
| `lib/data` | Models, API client (token refresh, offline copies), mock backend |
| `lib/state` | Riverpod providers and the logic behind Tine's messages |
| `lib/services` | Google sign-in, location pings, on-device nudges |
| `lib/widgets` | Shared pieces, Tine and the illustrations (all drawn in code) |
| `lib/screens` | One file per screen |

The JSON the app expects from the server is in
[docs/api-contract.md](docs/api-contract.md).

## Before release

- Add push: create a Firebase project and add `firebase_messaging`, then send
  the device token to `POST /me/devices`.
- Create the Google OAuth clients (web, Android).
- Sign Android release builds with your own key; they use the debug key now.
- Fill in the contact email and date in `lib/screens/privacy_screen.dart`.
