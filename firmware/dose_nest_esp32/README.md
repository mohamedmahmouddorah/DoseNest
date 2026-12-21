# DoseNest ESP32 firmware

This sketch replaces the old `setup()` self-test with the real DoseNest device
protocol. Firebase is not used on the board.

The standalone sketch that runs all three boxes from `setup()` is a wiring
self-test only. It does not contact the API, so the Flutter app cannot see or
control that sketch. Flash this REST sketch for the physical app integration.

## Setup

1. Install libraries:
   - `ESP32Servo`
   - `ArduinoJson`
   - `WiFi` / `HTTPClient` / `WiFiClientSecure` (bundled with ESP32 core)
2. Open `dose_nest_esp32.ino`.
3. Copy `secrets.example.h` to `secrets.h` and set your local Wi-Fi credentials and device-scope API key. `secrets.h` is ignored by Git and must not be committed.
4. Set `BASE_URL` in the sketch if your API address differs from the default.
5. For local development over plain HTTP, set `#define USE_TLS 0` and use a
   `http://...` base URL. For production keep TLS enabled and replace
   `secureClient.setInsecure()` with a pinned root CA certificate.
6. Flash to the ESP32.

## Behavior

- Polls `GET /api/device/commands/next` every 5 seconds.
- Executes `OPEN` and `CLOSE`/`LOCK` commands for boxes `1..3`.
- Deduplicates by `command_id` and saves the last executed ID in ESP32 NVS, so
  a retry after a reboot is ACKed without opening the drawer a second time.
- Waits for an active dose session to finish before polling for another command.
- ACKs via `POST /api/device/commands/{id}/complete` immediately after opening.
- Reports servo, lock, LED, and sensor state to
  `POST /api/device/boxes/status` after a box changes state.
- Sends heartbeat every 25 seconds and box status on boot, on every state
  change, and every 60 seconds.
- Reads the ultrasonic sensor every 300 ms and reports sensor availability,
  hand detection, and distance with heartbeats and box status updates.
- Uses a non-blocking state machine for the 8-second hand check and 1-minute
  buzzer window, so polling/heartbeat keep running.
- Closes the drawer after the hand has been detected and then leaves the
  closing area. Hand detection alone does not mark the medicine as taken.
- A dose found late is marked `missed` by the server; the board never opens a
  box without a command.

## Timing with the app reminders

The API generates the `OPEN` command at the scheduled dose time `T` (when the
board polls within the 5-minute grace window), so the box opens at `T`. The
Flutter app schedules its local reminders against the same `Africa/Cairo`
schedule time:

- `T - 2 minutes`: reminder before the dose time (always).
- `T`: board receives `OPEN` and the box opens with the green LED.
- `T + 1 minute`: follow-up reminder if the dose is still not confirmed as
  taken in the app. Confirming the dose cancels this follow-up.

The API deliberately separates hardware `opened` from patient `confirmed`, and
device-scope keys cannot call the confirmation endpoint. The board therefore
keeps its hand-sensor check and buzzer local: it reports the command as
`executed` (dose log `opened`) and closes or alerts the box, while the patient
still confirms intake in the app so the follow-up reminder is cancelled. This
hardware sketch has no load cell, so it cannot verify pill removal or weight
change; the app does not infer intake from hand detection or drawer closure.

To close a box when the patient confirms a dose in the app, the API's existing
`POST /api/dose-logs/{id}/confirm` handler must enqueue a `CLOSE` device command
for that dose's box. The board polls for it every five seconds, closes the
servo, and ACKs the command. The API should set the box `lock_status` to
`LOCKED` when it receives that ACK. The Flutter client and deployed API source
must implement the same command flow; adding the command only to the board does
not close the servo when a dose is confirmed.

The standalone sketch that runs the three boxes sequentially from `setup()`
is only for wiring/hardware verification. Flash this REST firmware for normal
use with the app, and make sure `DEVICE_API_KEY` is the device-scope key.

## Pin map

| Function | Pins |
| --- | --- |
| Servos (boxes 1, 2, 3) | 13, 4, 14 |
| Green LEDs | 26, 33, 27 |
| Red LEDs | 25, 32, 23 |
| Ultrasonic trig / echo | 5 / 18 |
| Buzzer | 19 |

## Physical wiring notes

- GPIO12 is avoided because it is an ESP32 boot-strapping pin. Move box 2's
  servo signal wire to GPIO4.
- Power the servos from a separate regulated 5 V supply sized for their stall
  current. Connect that supply's ground to ESP32 ground; do not power the
  servos from the ESP32 3.3 V pin.
- A common HC-SR04 is powered from 5 V and its ECHO output is 5 V. Do not wire
  ECHO directly to ESP32 GPIO18. Use a divider: ECHO → 1 kΩ → GPIO18, with
  2 kΩ from GPIO18 to GND. Connect sensor ground to ESP32 ground. TRIG can
  connect directly to GPIO5.

## Flutter side

Build/run the app with the **app-scope** key:

```powershell
flutter run --dart-define=DOSE_NEST_APP_KEY=YOUR_APP_API_KEY
```
