# Study Coach watch app (Wear OS)

The smartwatch nudge from the Study Coach presentation: when the student's heart is
calm and the room is quiet, the watch buzzes and asks **"Do you have 2 minutes?"**
(«معاك دقيقتين؟»). **Yes** opens a 2-minute session in the phone app; **Not now** waits
longer before asking again.

## How it decides

Every 5 minutes, while study nudges are on (`app/.../NudgeMonitorService.kt`):

1. **Time checks, no sensors:** no nudges 23:00–08:00, during a session the watch
   started, within 45 minutes of the last nudge, while snoozed, or after 4 nudges today.
2. **Heart rate (Health Services):** reads for 40 seconds. Calm means the median is at
   most 8 bpm above the student's **own resting rate** and the readings are steady.
   The presentation's "about 60" is only the starting value: after 120 readings the
   watch uses the 10th percentile of the student's last 7 days instead.
3. **Quiet room (microphone):** only when the heart is calm, listens for 4 seconds and
   turns each 200 ms chunk into a loudness number (dBFS). Quiet means the median chunk
   is at or below -50 dBFS, so one cough doesn't count. **Audio is never saved or sent.**
4. **Nudge:** a buzzing notification with Yes / Not now, also on its own screen.
   "Not now" waits 90 minutes, then 3 hours, then 6 hours at most.

All thresholds are in `nudge-core/.../NudgeConfig.kt`; the logic is plain Kotlin in
`nudge-core` with unit tests.

## Yes → the phone

The watch sends `studycoach://app/session/quick?minutes=2&source=watch` to the phone
with `RemoteActivityHelper` (Wearable Data Layer). The phone app
(`apps/mobile`, route `/session/quick`) picks the course with the lowest mastery and
opens a 3-question quiz on its newest lecture.

The watch app uses the same application id as the phone app
(`com.studycoach.study_coach`), which Google Play needs to pair them.

Study reminders the phone app posts as notifications show on the watch through
Android's normal notification bridging, as long as they aren't marked local-only.

## Build

```bash
cd apps/watch
./gradlew :nudge-core:test -Pwatch.coreOnly=true   # logic only, no Android SDK needed
./gradlew :app:assembleDebug                       # Wear OS app, needs the Android SDK
```

CI (`.github/workflows/watch.yml`) runs both and uploads the debug APK.

## What needs a real watch

- Heart-rate readings and permissions (Wear OS 3+; Wear OS 6 uses the health permission).
- How loud a "quiet" room reads on that watch's microphone: tune `quietThresholdDbfs`.
- Opening the session on a paired phone with the phone app installed.
- After a reboot the checks start again only when the watch app is opened (Android
  doesn't let a microphone service restart itself in the background).
