# App screenshot gallery

[Project overview](../../README.md) · [How recording works](../../lib/README.md) · [JSON exports](../../lib/data/README.md) · [Android checks](../android-verification.md)

These screenshots use simulated sensor inputs and test records.

## Tracking

Check that the phone has a position and a speed reading. Tap **Start run** and choose a vehicle.

<img src="tracking-ready.png" width="240" alt="Tracking ready with current location, speed and vibration"> <img src="select-vehicle.png" width="240" alt="Vehicle selection showing Bike, E-Scooter, Car and Custom">

During the run, the app shows the [last recorded point](../../lib/README.md#tracking). End the run to add tags and save it.

<img src="active-tracking.png" width="240" alt="Active tracking showing the latest GPS point, speed and vibration readings"> <img src="save-run.png" width="240" alt="Save run dialog with an optional tag">

## Labeling

Once the phone has a position, tap **Start labeling** to review the [timing and movement settings](../../lib/README.md#labelling).

<img src="labeling-waiting.png" width="240" alt="Labeling waiting for location data"> <img src="labeling-setup.png" width="240" alt="Labeling setup with timing, erase window and movement controls">

Tap a rating when the road surface changes. The selected button pulses. The card above it shows the last saved point, which can still carry the previous rating while the app waits for the next sample.

<img src="active-labeling.png" width="240" alt="Active labeling with a Good road-quality point saved"> <img src="active-labeling-medium.png" width="240" alt="Active labeling after switching to Medium road quality">

Use **Undo action** to reverse a rating change or remove a pothole marker. **Pause** stops adding new GPS points to the session. Once you end a session, you can save it with or without tags.

<img src="active-labeling-good-undo.png" width="240" alt="Active labeling with the undo action available">
<img src="save-labeling-session.png" width="240" alt="Save session dialog showing an optional tag">

## History and transfers

Expand saved records to see their details and tags.

<img src="tracking-history.png" width="240" alt="Run history with a bike ride and an expanded car ride"> <img src="labeling-history.png" width="240" alt="Session history with an expanded session showing road-condition and pothole counts">

The pencil opens the editor for names and tags. Tracking runs also let you change the vehicle type. The bin opens a confirmation dialog before deleting a run or session.

<img src="edit-run.png" width="240" alt="Run editor showing the name, vehicle type and tag controls"> <img src="delete-session.png" width="240" alt="Confirmation dialog for deleting a labeling session">

The app shows the selected records before an upload or download. Both use the [same JSON format](../../lib/data/README.md). **Upload unsynced** requires an HTTPS server URL and credentials in **Settings**.

<img src="upload-runs.png" width="240" alt="Upload runs with two tracking runs selected in blue"> <img src="download-sessions.png" width="240" alt="Download sessions with two labeling sessions selected in purple">

## Settings and diagnostics

In **Settings**, test the server connection, choose [which device details to share](../../lib/data/README.md#device-details-and-network-requests) and check for app updates.

<img src="settings.png" width="240" alt="Settings showing connection fields, device-sharing options and the app update check">

Tap the bug icon in **History** to open **Run logs**. A red badge marks an unread report. The warning dialog also opens this screen. You can review the last normal run or a bug report. **Share** sends the report as text. If the matching run is still in History, the report also contains its JSON data with GPS positions and timestamps.

<img src="tracking-history-warning.png" width="240" alt="Run history with a test run that generated a warning and an unread diagnostic badge"> <img src="run-logs.png" width="240" alt="Run logs showing the last normal run and a bug report with one warning"> <img src="warning-detected.png" width="240" alt="Warning dialog offering to open the run log">

[Run the app](../../README.md#run-the-app) · [Try the device checks](../android-verification.md#recording-and-persistence)
