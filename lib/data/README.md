# JSON exports and uploads

[Project overview](../../README.md) · [How recording works](../README.md) · [History screens](../../docs/images/README.md#history-and-transfers) · [Tests](../../test/README.md)

In **History**, tap **Download runs** or **Download sessions**, select records and tap the download button again to choose a filename and folder. Uploads use the [same JSON builder](../services/run_history_provider.dart). Each file or request contains one kind of recording.

| Synthetic example | Default filename | Top-level array | POST route |
| --- | --- | --- | --- |
| [Tracking run](data_format.json) | `tracking_runs.json` | `runs` | `/upload` |
| [Labelling session](labeling_data_format.json) | `labeling_sessions.json` | `sessions` | `/upload-labels` |

Both examples describe the same invented stretch of road. Real exports include exact positions, times, names and tags.

## Reading a record

Each [record](../models/run.dart) has an `id`, `name`, `runType`, `tags`, `startTime` and `endTime`. The ID survives edits and upload retries. Two phones recording the same trip create separate IDs. Local sync status stays on the phone.

[Times](../utils/time_utils.dart) use ISO 8601 with an explicit UTC offset. On completion, `endTime` takes the timestamp of the last recorded point if one exists. An unset `endTime` is an empty string. Direct serialisation retains available microseconds. Point and label copies truncate to milliseconds, and Hive stores timestamps at millisecond precision. Compare instants after parsing the offset.

### Tracking runs

A `tracking` record adds `vehicleType` and a `points` array. Each [point](../models/run_point.dart) contains the following fields.

| Field | Meaning |
| --- | --- |
| `timestamp` | Device time when the app assembled the point |
| `location.lat`, `location.lon` | Latitude and longitude in decimal degrees |
| `speed` | Processed speed in km/h |
| `vibration.x`, `vibration.y`, `vibration.z` | Components of the selected acceleration vector in m/s² |
| `magnitude` | Length of that vector in m/s², including gravity |

The [example](data_format.json) starts with a magnitude of 13 m/s². See [the display calculation](../README.md#what-the-vibration-display-means) for why the app shows 3.19 m/s².

### Labelling sessions

A `labeling` record contains two arrays with different meanings.

- `labelEvents` records rating changes. Each entry has a tap time (`tClient`) and a `label` of `good`, `medium` or `bad`.
- `labeledPoints` records rated positions. Each entry has a `timestamp`, `location`, `label` and `isPothole` flag.

In the [example](labeling_data_format.json), the passenger selects `medium` once. A pothole tap at `12:00:02.430` with a 350 ms offset targets `12:00:02.080`, the timestamp of the second point. That point has a `bad` rating and `isPothole` set to `true`. The third point still has the original `medium` rating because the pothole marker leaves the selected rating unchanged. The pipeline uses `labeledPoints` for spatial matching.

## From JSON to the study dataset

In the study, the phones uploaded JSON to a Go service. To reduce the effect of handling the phone, the service trimmed the first and last five sensor points of each run. It also excluded zero-speed readings before storing the remaining points in OpenSearch.

Local JSON files retain the full recording. The Road Quality Measurement Pipeline takes two CSV tables as input. To build them from local exports, expand the arrays below.

| Source | One row per | Columns used for matching and modelling |
| --- | --- | --- |
| `runs[].points[]` | Sensor point | Carry down `vehicleType`. Keep `timestamp` and `speed`. Expand location into `lat`, `lon` and acceleration into `vibration_x`, `vibration_y`, `vibration_z`. |
| `sessions[].labeledPoints[]` | Rated position | Keep `timestamp` and `label`, and expand location into `lat` and `lon`. Preserve `isPothole` separately if needed. |

The two phones recorded slightly different positions even in the same car. The pipeline kept car readings above 3 km/h and paired them with ratings within **5 m and 60 seconds**. The time limit helps separate repeat visits to the same street.

In the local examples, each rated position falls about 0.22 m from its matching sensor point and has a timestamp 80 ms later.

| [Sensor time](data_format.json) | [Rating time](labeling_data_format.json) | Speed | Matched rating |
| --- | --- | --- | --- |
| `12:00:01.000` | `12:00:01.080` | 36 km/h | `medium` |
| `12:00:02.000` | `12:00:02.080` | 25 km/h | `bad` (pothole) |
| `12:00:03.000` | `12:00:03.080` | 25 km/h | `medium` |

## Device details and network requests

The [sharing settings](../services/device_meta_service.dart) apply to downloads and uploads. With both switches off, the payload omits `deviceInfo`. Sharing the hash adds `deviceInfo.deviceHash` when available. Sharing device details adds `model`, `manufacturer` and `os` inside that same object. Those values can be null.

In **Settings**, enter an HTTPS base URL and credentials. The app stores them in Flutter Secure Storage, [derives both routes](../services/url_routes.dart) and uses HTTP Basic authentication. Connection checks and uploads do not follow redirects. **Check connection** posts `{"sessions":[]}` to `/upload-labels`. Success confirms that the server accepted an empty batch. Test each route with a recording to verify storage.

**Upload unsynced** selects completed records that still need uploading. Active recordings stay visible in History and cannot be uploaded. Changing a name, vehicle type or tags marks the record as unsynced and keeps its ID.

Each upload sends UTF-8 JSON and allows 30 seconds for the HTTP exchange. A 2xx response triggers a separate local sync status update. If the server rejects a batch with HTTP 413, the app can retry one record at a time.

[Export contract tests](../../test/features/data_export/data_contract_test.dart) · [Check transfers on Android](../../docs/android-verification.md#exports-and-uploads)
