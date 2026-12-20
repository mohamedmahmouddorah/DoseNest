# DoseNest ESP32 firmware

This sketch replaces the old `setup()` self-test with the real DoseNest device
protocol. Firebase is not used on the board.

## Setup

1. Install libraries:
   - `ESP32Servo`
   - `ArduinoJson`
   - `WiFi` / `HTTPClient` / `WiFiClientSecure` (bundled with ESP32 core)
2. Open `dose_nest_esp32.ino`.
3. Fill in:
   - `WIFI_SSID`, `WIFI_PASSWORD`
   - `BASE_URL` (default `https://dose-nest-api.cloider.app`)
   - `DEVICE_API_KEY` — the **device-scope** key, not the Flutter app key.
4. For local development over plain HTTP, set `#define USE_TLS 0` and use a
   `http://...` base URL. For production keep TLS enabled and replace
   `secureClient.setInsecure()` with a pinned root CA certificate.
5. Flash to the ESP32.

## Behavior

- Polls `GET /api/device/commands/next` every 5 seconds.
- Executes only `action == "OPEN"` for boxes `1..3`.
- Deduplicates by `command_id`; a redelivered command is never opened twice —
  it is only ACKed again.
- ACKs via `POST /api/device/commands/{id}/complete` immediately after opening.
- Sends heartbeat every 25 seconds and box status on boot, on every state
  change, and every 60 seconds.
- Reads the ultrasonic hand/distance sensor every 300 ms and sends its
  availability and detected/clear state with heartbeat and box status updates.
- Uses a non-blocking state machine for the 8-second hand check and 10-second
  buzzer window, so polling/heartbeat keep running.
- A dose found late is marked `missed` by the server; the board never opens a
  box without a command.

## Pin map

| Function | Pins |
| --- | --- |
| Servos | 13, 12, 14 |
| Green LEDs | 26, 33, 27 |
| Red LEDs | 25, 32, 23 |
| Ultrasonic trig / echo | 5 / 18 |
| Buzzer | 19 |

## Flutter side

Build/run the app with the **app-scope** key:

```powershell
flutter run --dart-define=DOSE_NEST_APP_KEY=YOUR_APP_API_KEY
```
