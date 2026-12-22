# Verifying a recording on Android

[Project overview](../README.md) · [Recording screens](images/README.md) · [Automated tests](../test/README.md)

Does the phone keep recording when the screen turns off? A short run on a physical phone tests how Android’s battery settings affect sensor delivery. The [release APK](../README.md#run-the-app) supports offline recording and export.

## Recording and persistence

The app requests location access while in use and in the background. It also asks for permission to show notifications and for an exemption from battery optimisation.

For example, on a three-minute drive, a passenger can turn the screen off for the middle minute. The foreground notification shows that the service is running. The recorded points show whether measurements continued throughout the drive.

Once the run is saved, its duration and point count in **History** should stay the same after the app restarts. If Android interrupts a run before it ends, the app [recovers the last saved copy](../lib/README.md#saving-and-recovery). It saves every 13 seconds, so recent points can be lost.

## Exports and uploads

In **History**, **Download runs** opens Android’s file picker. The [exported JSON](../lib/data/README.md#tracking-runs) contains precise locations and timestamps. A gap that coincides with the screen-off period warrants investigation, especially if points arrived regularly before and after it.

For an optional HTTPS upload, the same record ID links the local run to the server’s copy. This helps confirm receipt if the request times out.

## Building the APK

With the [development environment](../README.md#run-the-app) set up, a local debug build requires no release credentials.

```sh
flutter pub get --enforce-lockfile
flutter build apk --debug --no-pub
```
