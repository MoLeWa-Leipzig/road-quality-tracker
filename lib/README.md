# How recording works

[Project overview](../README.md) · [Screenshots](../docs/images/README.md) · [JSON exports](data/README.md) · [Tests](../test/README.md)

On drives without manual ratings, the app records acceleration, speed and GPS position on a single phone secured in the car.

On reference drives, a passenger uses the same app on a second phone to rate the road surface. Each phone saves its own recording locally. The pipeline [matches the two recordings after the drive](data/README.md#from-json-to-the-study-dataset).

## Architecture

```mermaid
flowchart TD
    A[Accelerometer] --> T[RunTracker]
    R[Android rotation vector] -->|Kotlin EventChannel| T
    G[Location and speed] --> T
    G --> L[LabelingController]
    B[Passenger input] --> L
    T -->|RunPoint| H[Tracking history]
    L -->|LabelEvent and LabeledPoint| S[Labelling history]
    H --> X[(Hive runs)]
    S --> Y[(Hive sessions)]
    X --> J[JSON export or upload]
    Y --> J
```

The [controllers](main.dart) keep recording when users switch tabs. Each writes to a separate Hive box. The [foreground service](services/background_service.dart) manages the Android recording notification.

## Tracking

[RunTracker](services/run_tracker.dart) requests a location update every second and receives accelerometer samples roughly every 200 ms. These rates are approximate. The timestamps in the [JSON export](data/README.md#tracking-runs) show the actual intervals between recorded points.

![The tracker rotates each acceleration sample using the latest orientation, then pairs the peak sample with position and speed on a location update.](../docs/images/tracking-measurement.png)

[Android](../android/app/src/main/kotlin/com/molewa/road_quality_tracker/MainActivity.kt) sends rotation vectors to Flutter through an [event channel](services/rotation_vector_stream.dart). The tracker uses the latest orientation to rotate acceleration into east, north and up (ENU) coordinates. Until the first rotation arrives, it uses the phone’s axes.

The tracker keeps the acceleration vector with the largest magnitude to capture short bumps between GPS updates. The app timestamps each point when it combines the peak with position and speed.

The tracker [checks the age of each reading](models/sensor_snapshot.dart) from the time it arrives. It skips a point if a coordinate is missing or a reading is over a second old.

The tracker converts speed to km/h and sets readings below 1 km/h to zero. If a previous speed is still buffered, it gives the new reading 90% weight and the buffered value 10%. Recording a point clears the buffer. The app stores missing speed as zero, so the export cannot distinguish it from a stop.

### What the vibration display means

In the [example](data/data_format.json), the app exports a magnitude of **13 m/s²** for the vector (3, 4, 12), including gravity. It applies `max(0, magnitude − 9.813)` to calculate the [displayed vibration](models/run_point.dart) of **3.19 m/s²**.

## Labelling

The passenger taps **Good**, **Medium** or **Bad** when the road surface changes. The [controller](services/label_controller.dart) applies that rating to successive GPS positions. One tap can therefore produce many rated points.

The app buffers positions to allow for reaction time. The offset is configurable and was **350 ms** on both reference drives. A new rating could apply to a position recorded just before the tap. The app accepted points at least 200 ms apart and required 1 m of movement for intervals under 400 ms.

When the passenger [marks a pothole](data/README.md#labelling-sessions), the app records a single `bad` point and keeps the current rating for the surrounding road.

Tracking and labelling share the phone’s location service. Opening the labelling tab can change the requested GPS interval.

## Saving and recovery

Both controllers save locally at the start and every 13 seconds. If a write fails, the [next checkpoint](services/run_history_provider.dart) retries with the full recording. Tracking also saves the completed run [before the tag dialog opens](services/run_tracker.dart).

After an interruption, the [run logger](services/run_logger.dart) uses the last saved measurement to [recover the end time](../test/regressions/interrupted_run_end_time_test.dart) when available. Points still in memory can be lost.

[JSON examples](data/README.md) · [Recording and storage on Android](../docs/android-verification.md#recording-and-persistence)
