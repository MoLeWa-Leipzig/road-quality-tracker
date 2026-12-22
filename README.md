# Road Quality Tracker

Road Quality Tracker is a Flutter app for Android that records smartphone sensor data and manual ratings of road conditions. As part of *Mobilität – Leipzig im Wandel* (MoLeWa), we studied whether these measurements could help municipalities decide which streets to inspect first.

On reference drives, one phone recorded acceleration, speed and GPS position. A passenger rated the road surface on a second phone so that tapping the screen would not disturb the acceleration measurements. Both phones could record offline.

[Field study](#leipzig-field-study) · [Run the app](#run-the-app) · [Recording and architecture](lib/README.md) · [JSON exports](lib/data/README.md) · [Screenshots](docs/images/README.md) · [Android checks](docs/android-verification.md)

## App walkthrough

<img src="docs/images/active-tracking.png" width="220" alt="Tracking a car journey with the latest speed, position and vibration readings"> <img src="docs/images/active-labeling-medium.png" width="220" alt="Labeling a road as Medium with separate controls for potholes and undo"> <img src="docs/images/labeling-history.png" width="220" alt="History showing a saved session with counts for each road condition and potholes">

1. **[Tracking](lib/README.md#tracking)** — Tap **Start run** and choose a vehicle. Each recorded point pairs a GPS position and speed with a peak acceleration sample.
2. **[Labeling](lib/README.md#labelling)** — Select **Good**, **Medium** or **Bad** when the road condition changes. You can set an offset to account for reaction time, flag individual potholes, undo a change or erase points recorded in the last few seconds.
3. **[History](lib/data/README.md)** — Review saved runs and sessions on the phone. Edit names and tags, export selected records as JSON or upload them to a configured server.

The [screenshot gallery](docs/images/README.md) shows the full workflow with simulated sensor readings and test records.

## Leipzig field study

We collected **124,277 sensor points** on car, bicycle and e-scooter journeys in Leipzig, Germany. The modelling study focused on the 79,541 car readings.

On two reference drives covering **about 185 km in 5½ hours**, a passenger labeled, by tapping a new rating whenever the road condition changed. The app applied each rating to successive GPS positions, producing **15,463 rated positions**.

Road Quality Tracker collects the data in both phases below. The separate Road Quality Measurement Pipeline matched 10,556 car readings to at least one rated position and used those matches to train models. On later drives, the pipeline can estimate and map road conditions from one phone’s readings without passenger input.

![Two phones record sensor readings and passenger ratings for model training. On later drives, one phone supplies readings for the trained model to score and map.](docs/images/system-overview.png)

Read more about the implementation in: [How the recordings are matched](lib/data/README.md#from-json-to-the-study-dataset).

## Run the app

To install the app on an Android phone, download `app-release.apk` from the [latest GitHub release](https://github.com/MoLeWa-Leipzig/road-quality-tracker/releases/latest) and open it on the phone.

To build from source, use Flutter **3.29.3**, Dart **3.7.2**, Java **17** and the Android SDK. Connect an Android phone or start an emulator with location and motion input.

```sh
flutter --version
flutter pub get --enforce-lockfile
flutter devices
```

Replace `<device-id>` with the Android device listed by Flutter.

```sh
flutter run --debug --no-pub -d <device-id>
```

For a first recording, enable location services, open **Tracking** and wait for sensor readings. Tap **Start run**, select a vehicle, then end and save the run. Open **History** to check the point count. Recording and JSON export work without an upload server. The app also checks GitHub Releases for updates at startup.

You can run the [automated tests](test/README.md) locally with `flutter test`.

The [Android verification guide](docs/android-verification.md) covers permissions, recording with the screen off and building a debug APK.

## Follow a measurement

The [sensor diagram](lib/README.md#tracking) shows how the app selects one acceleration sample for each recorded point. The [data export guide](lib/data/README.md) explains the fields in both example files.

| Example | What to look for |
| --- | --- |
| [Tracking run](lib/data/data_format.json) | How the exported acceleration vector relates to the vibration value on screen |
| [Labelling session](lib/data/labeling_data_format.json) | How a passenger can mark a pothole without changing the rating for the surrounding road |

Both examples use invented data. Real exports include precise positions and timestamps.

## License

Road Quality Tracker is licensed under the [Apache License, Version 2.0](LICENSE).
