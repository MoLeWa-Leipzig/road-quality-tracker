# Testing

## Run the checks

Run these commands from the [project root](../README.md#run-the-app).

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
dart format --output=none --set-exit-if-changed lib test
flutter test --no-pub
```

## What the suite covers

[Feature tests](features/) cover tracking, labelling, local storage and data transfers. [Regression tests](regressions/) check cases such as stale GPS readings and interrupted recordings.

## Verification limits

The tests simulate sensor input and HTTP responses. Use an [Android device](../docs/android-verification.md) to check permissions and screen-off recording, and a live server to verify uploads.
