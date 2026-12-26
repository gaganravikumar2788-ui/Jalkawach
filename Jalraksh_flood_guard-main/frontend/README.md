# Jalkawach

Jalkawach is a Flutter mobile and web app for flood preparedness and emergency awareness in India. It includes flood-risk estimates, weather, a hazard map, official advisories, shelters, safety guidance, and emergency contacts. Its location search covers Indian settlements returned by the geocoding provider.

## Prediction and warning sources

Flood scores are experimental estimates from the repository's Random Forest model and environmental forecast inputs. They are not official warnings and have not been validated for operational evacuation decisions. Government advisories are displayed separately from model estimates and identify the issuing source. During an emergency, follow NDMA, CWC, IMD, and local authority instructions.

The default API URL is the Jalkawach Render backend. Set `API_BASE_URL` at build time to use another backend.

## Firebase push setup

The client includes an opt-in Firebase Messaging adapter. Register Android, iOS, and web apps in a Firebase project, enable Cloud Messaging, and provide `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, and `FIREBASE_PROJECT_ID` at build time. Web push also needs `FIREBASE_WEB_VAPID_KEY`. The permission request should be made only after a user opts in. A Firebase server credential and a deployed alert-dispatch worker are still required before targeted push alerts can be sent.

## Run locally

Install Flutter, then run:

```sh
flutter pub get
flutter run -d chrome
```

To run on another device, use `flutter devices` and replace `chrome` with its device ID.
