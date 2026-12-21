/*
 * DoseNest ESP32 controller — REST API edition
 *
 * Replaces the old setup() self-test with the real device flow:
 *   - Wi-Fi STA with backoff
 *   - heartbeat every 25s
 *   - box status on boot / state change / every 60s
 *   - poll GET /api/device/commands/next every 5s
 *   - strict OPEN whitelist + command_id deduplication
 *   - immediate POST /api/device/commands/{id}/complete
 *   - hand detection as a non-blocking state machine (no long delay loops)
 *
 * Firebase is NOT used here. This firmware uses DEVICE_API_KEY.
 * The Flutter app uses APP_API_KEY via --dart-define=DOSE_NEST_APP_KEY=...
 */

#include <ArduinoJson.h>
#include <ESP32Servo.h>
#include <HTTPClient.h>
#include <Preferences.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <cstring>

// ------------------------------------------------------------------ config
static const char* WIFI_SSID = "YOUR_WIFI_SSID";
static const char* WIFI_PASSWORD = "YOUR_WIFI_PASSWORD";

// Hosted API. Set USE_TLS to 0 only for a local http:// server.
static const char* BASE_URL = "https://dose-nest-api.cloider.app";
static const char* DEVICE_API_KEY = "YOUR_DEVICE_API_KEY";
static const char* FIRMWARE_VERSION = "1.0.0";

#define USE_TLS 1

// ------------------------------------------------------------------- pins
// GPIO12 is a boot-strapping pin on classic ESP32 boards. Use GPIO4 for box 2.
static const int SERVO_PINS[3] = {13, 4, 14};
static const int GREEN_LED_PINS[3] = {26, 33, 27};
static const int RED_LED_PINS[3] = {25, 32, 23};
static const int TRIG_PIN = 5;
static const int ECHO_PIN = 18;
static const int BUZZER_PIN = 19;

static const int BUZZER_FREQUENCY = 2000;
static const int ANGLE_CLOSED = 0;
static const int ANGLE_OPEN = 90;
static const float HAND_DISTANCE_CM = 20.0;

// ----------------------------------------------------------------- timing
static const unsigned long POLL_INTERVAL_MS = 5000;
static const unsigned long HEARTBEAT_INTERVAL_MS = 25000;
static const unsigned long STATUS_INTERVAL_MS = 60000;
static const unsigned long CHECK_WINDOW_MS = 8000;
static const unsigned long BUZZER_DURATION_MS = 60000;
static const unsigned long SENSOR_INTERVAL_MS = 300;
static const unsigned long BUZZER_TOGGLE_MS = 250;
static const unsigned long HTTP_TIMEOUT_MS = 5000;
static const float MAX_DISTANCE_CM = 400.0;

// ------------------------------------------------------------------ state
Servo drawers[3];
Preferences commandPreferences;
bool commandPreferencesReady = false;

const char* ledState[3] = {"OFF", "OFF", "OFF"};
const char* lockState[3] = {"LOCKED", "LOCKED", "LOCKED"};

long lastExecutedCommandId = -1;
unsigned long lastPollMs = 0;
unsigned long lastHeartbeatMs = 0;
unsigned long lastStatusMs = 0;
unsigned long lastWifiAttemptMs = 0;
unsigned long lastSensorReadMs = 0;
unsigned long wifiBackoffMs = 1000;
bool wasConnected = false;
float lastDistanceCm = 999.0;
bool sensorAvailable = false;
bool handDetected = false;
bool lastSensorAvailable = false;
bool lastHandDetected = false;

struct DoseSession {
  bool active = false;
  long commandId = -1;
  int boxNumber = 0;
  int boxIndex = -1;
  unsigned long startedAt = 0;
  unsigned long lastSensorMs = 0;
  bool alarm = false;
  unsigned long alarmStartMs = 0;
  unsigned long lastBuzzMs = 0;
  bool buzzerOn = false;
  bool handWasDetected = false;
};

DoseSession session;

#if USE_TLS
WiFiClientSecure secureClient;
#endif

// ---------------------------------------------------------------- wifi
void reconnectWiFi() {
  const unsigned long now = millis();
  if (now - lastWifiAttemptMs < wifiBackoffMs) return;

  lastWifiAttemptMs = now;
  wifiBackoffMs = wifiBackoffMs < 30000 ? wifiBackoffMs * 2 : 30000;
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.println("Wi-Fi reconnect attempt started.");
}

void onWiFiConnected() {
  wasConnected = true;
  wifiBackoffMs = 1000;
  const unsigned long now = millis();
  lastHeartbeatMs = now;
  lastStatusMs = now;
  lastPollMs = now;

  Serial.print("Wi-Fi connected. IP: ");
  Serial.println(WiFi.localIP());

  sendHeartbeat();
  sendBoxStatus();
}

// ---------------------------------------------------------------- http
bool beginRequest(HTTPClient& http, const String& path) {
  const String url = String(BASE_URL) + path;
#if USE_TLS
  http.begin(secureClient, url);
#else
  http.begin(url);
#endif
  http.addHeader("X-API-KEY", DEVICE_API_KEY);
  http.addHeader("Accept", "application/json");
  http.setTimeout(HTTP_TIMEOUT_MS);
  return true;
}

bool postJson(const char* path, const String& body) {
  HTTPClient http;
  beginRequest(http, path);
  http.addHeader("Content-Type", "application/json");
  const int code = http.POST(body);
  http.end();
  return code >= 200 && code < 300;
}

void sendHeartbeat() {
  if (WiFi.status() != WL_CONNECTED) return;

  StaticJsonDocument<256> doc;
  doc["firmware_version"] = FIRMWARE_VERSION;
  doc["uptime_seconds"] = millis() / 1000;
  doc["sensor_status"] = sensorAvailable ? "AVAILABLE" : "UNAVAILABLE";
  doc["hand_sensor_status"] = handDetected ? "DETECTED" : "CLEAR";
  doc["distance_sensor_status"] = sensorAvailable ? "OK" : "UNAVAILABLE";
  if (sensorAvailable) {
    doc["distance_cm"] = lastDistanceCm;
  } else {
    doc["distance_cm"] = nullptr;
  }

  String body;
  serializeJson(doc, body);
  postJson("/api/device/heartbeat", body);
}

void sendBoxStatus() {
  if (WiFi.status() != WL_CONNECTED) return;

  StaticJsonDocument<768> doc;
  JsonArray boxes = doc.createNestedArray("boxes");
  for (int i = 0; i < 3; i++) {
    JsonObject box = boxes.createNestedObject();
    box["box_number"] = i + 1;
    box["led_status"] = ledState[i];
    box["lock_status"] = lockState[i];
    box["sensor_status"] = sensorAvailable ? "AVAILABLE" : "UNAVAILABLE";
    box["hand_sensor_status"] = handDetected ? "DETECTED" : "CLEAR";
    box["distance_sensor_status"] = sensorAvailable ? "OK" : "UNAVAILABLE";
    if (sensorAvailable) {
      box["distance_cm"] = lastDistanceCm;
    } else {
      box["distance_cm"] = nullptr;
    }
  }

  String body;
  serializeJson(doc, body);
  postJson("/api/device/boxes/status", body);
}

bool acknowledgeCommand(long commandId, int boxId, bool ok,
                        const char* errorMessage = nullptr) {
  StaticJsonDocument<256> doc;
  doc["status"] = ok ? "executed" : "failed";
  doc["box_id"] = boxId;
  if (!ok && errorMessage != nullptr) {
    doc["error_message"] = errorMessage;
  }

  String body;
  serializeJson(doc, body);

  const String path = String("/api/device/commands/") + String(commandId) +
                      "/complete";
  for (int attempt = 0; attempt < 3; attempt++) {
    if (postJson(path.c_str(), body)) return true;
    delay(500 * (attempt + 1));
  }
  return false;
}

// ------------------------------------------------------------- hardware
float readDistanceCm() {
  digitalWrite(TRIG_PIN, LOW);
  delayMicroseconds(2);
  digitalWrite(TRIG_PIN, HIGH);
  delayMicroseconds(10);
  digitalWrite(TRIG_PIN, LOW);

  const long duration = pulseIn(ECHO_PIN, HIGH, 30000);
  if (duration == 0) return 999.0;
  return (duration * 0.0343f) / 2.0f;
}

void updateSensors(unsigned long now) {
  if (now - lastSensorReadMs < SENSOR_INTERVAL_MS) return;
  lastSensorReadMs = now;

  const float distance = readDistanceCm();
  sensorAvailable = distance > 0.0 && distance < MAX_DISTANCE_CM;
  lastDistanceCm = sensorAvailable ? distance : 999.0;
  handDetected = sensorAvailable && distance < HAND_DISTANCE_CM;

  if (sensorAvailable != lastSensorAvailable ||
      handDetected != lastHandDetected) {
    lastSensorAvailable = sensorAvailable;
    lastHandDetected = handDetected;
    sendBoxStatus();
  }
}

void setLed(int index, bool green, bool red) {
  digitalWrite(GREEN_LED_PINS[index], green ? HIGH : LOW);
  digitalWrite(RED_LED_PINS[index], red ? HIGH : LOW);
  ledState[index] = green ? "GREEN" : (red ? "RED" : "OFF");
}

void setAllLeds(bool green, bool red) {
  for (int i = 0; i < 3; i++) setLed(i, green, red);
}

void resetIndicators() {
  setAllLeds(false, false);
  noTone(BUZZER_PIN);
}

void stopBuzzer() {
  session.buzzerOn = false;
  noTone(BUZZER_PIN);
}

bool openBox(int boxNumber) {
  const int index = boxNumber - 1;
  drawers[index].write(ANGLE_OPEN);
  setLed(index, true, false);
  lockState[index] = "UNLOCKED";
  sendBoxStatus();
  return drawers[index].attached();
}

void closeBox(int boxNumber) {
  const int index = boxNumber - 1;
  drawers[index].write(ANGLE_CLOSED);
  setLed(index, false, false);
  lockState[index] = "LOCKED";
  sendBoxStatus();
}

// -------------------------------------------------------- dose state machine
void beginDoseSession(long commandId, int boxNumber) {
  if (session.active) {
    stopBuzzer();
    closeBox(session.boxNumber);
    session.active = false;
  }

  const int index = boxNumber - 1;
  const unsigned long now = millis();
  session.active = true;
  session.commandId = commandId;
  session.boxNumber = boxNumber;
  session.boxIndex = index;
  session.startedAt = now;
  session.lastSensorMs = now;
  session.alarm = false;
  session.alarmStartMs = 0;
  session.lastBuzzMs = 0;
  session.handWasDetected = false;
}

void startAlarm(unsigned long now) {
  session.alarm = true;
  session.alarmStartMs = now;
  session.lastBuzzMs = 0;
  setLed(session.boxIndex, false, true);
  sendBoxStatus();
}

void updateBuzzer(unsigned long now) {
  if (!session.alarm) return;
  if (now - session.lastBuzzMs < BUZZER_TOGGLE_MS) return;

  session.lastBuzzMs = now;
  session.buzzerOn = !session.buzzerOn;
  if (session.buzzerOn) {
    tone(BUZZER_PIN, BUZZER_FREQUENCY);
  } else {
    noTone(BUZZER_PIN);
  }
}

void finishHandled() {
  stopBuzzer();
  closeBox(session.boxNumber);
  session.active = false;
  Serial.printf("Command %ld -> hand cleared. Box %d closed.\n",
                session.commandId, session.boxNumber);
}

void finishMissed() {
  stopBuzzer();
  setLed(session.boxIndex, false, true);
  lockState[session.boxIndex] = "UNLOCKED";
  sendBoxStatus();
  session.active = false;
  Serial.printf("Command %ld -> missed. Box %d left open with red LED.\n",
                session.commandId, session.boxNumber);
}

void updateDoseSession() {
  if (!session.active) return;

  const unsigned long now = millis();

  if (now - session.lastSensorMs >= SENSOR_INTERVAL_MS) {
    session.lastSensorMs = now;
    if (sensorAvailable && handDetected) {
      session.handWasDetected = true;
    } else if (sensorAvailable && session.handWasDetected) {
      finishHandled();
      return;
    }
  }

  updateBuzzer(now);

  if (!session.alarm && now - session.startedAt >= CHECK_WINDOW_MS) {
    startAlarm(now);
    return;
  }

  if (session.alarm && now - session.alarmStartMs >= BUZZER_DURATION_MS) {
    finishMissed();
  }
}

// --------------------------------------------------------------- commands
void pollNextCommand() {
  // Let the active dose finish before requesting another command.
  if (WiFi.status() != WL_CONNECTED || session.active) return;

  HTTPClient http;
  beginRequest(http, "/api/device/commands/next");
  const int code = http.GET();
  if (code != 200) {
    http.end();
    return;
  }

  const String payload = http.getString();
  http.end();

  StaticJsonDocument<768> doc;
  if (deserializeJson(doc, payload) != DeserializationError::Ok) return;
  if (!doc["success"]) return;

  JsonObject data = doc["data"].as<JsonObject>();
  if (data.isNull() || !data.containsKey("command_id")) return;

  const long commandId = data["command_id"] | -1;
  const int boxNumber = data["box_number"] | 0;
  const int boxId = data["box_id"] | boxNumber;
  const char* action = data["action"].as<const char*>();

  if (commandId < 0) return;

  if (boxNumber < 1 || boxNumber > 3 || action == nullptr ||
      strcmp(action, "OPEN") != 0) {
    acknowledgeCommand(commandId, boxId, false,
                       "Unsupported command or invalid box_number");
    return;
  }

  // Duplicate delivery: never actuate twice. Only re-send the ACK.
  if (commandId == lastExecutedCommandId) {
    acknowledgeCommand(commandId, boxId, true);
    return;
  }

  beginDoseSession(commandId, boxNumber);
  const bool opened = openBox(boxNumber);
  if (!opened) {
    stopBuzzer();
    session.active = false;
    setLed(boxNumber - 1, false, true);
    lockState[boxNumber - 1] = "ERROR";
    sendBoxStatus();
    acknowledgeCommand(commandId, boxId, false, "Unable to unlock box");
    return;
  }

  lastExecutedCommandId = commandId;
  if (commandPreferencesReady &&
      commandPreferences.putLong("last_cmd", commandId) != sizeof(long)) {
    Serial.println("Warning: could not persist the last command ID.");
  }
  if (!acknowledgeCommand(commandId, boxId, true)) {
    Serial.printf("ACK failed for command %ld; server may redeliver.\n",
                  commandId);
  }
}

// ------------------------------------------------------------------ setup
void setup() {
  Serial.begin(115200);

  commandPreferencesReady = commandPreferences.begin("dosenest", false);
  if (commandPreferencesReady) {
    lastExecutedCommandId = commandPreferences.getLong("last_cmd", -1);
    Serial.printf("Last executed command ID: %ld\n", lastExecutedCommandId);
  } else {
    Serial.println("Warning: command deduplication will not survive a reboot.");
  }

  pinMode(TRIG_PIN, OUTPUT);
  pinMode(ECHO_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT);

  for (int i = 0; i < 3; i++) {
    pinMode(GREEN_LED_PINS[i], OUTPUT);
    pinMode(RED_LED_PINS[i], OUTPUT);
  }
  resetIndicators();

  for (int i = 0; i < 3; i++) {
    drawers[i].setPeriodHertz(50);
    drawers[i].attach(SERVO_PINS[i], 500, 2400);
    drawers[i].write(ANGLE_CLOSED);
    lockState[i] = "LOCKED";
  }

#if USE_TLS
  // For production, replace setInsecure() with a pinned root CA:
  // secureClient.setCACert(rootCACertificate);
  secureClient.setInsecure();
#endif

  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

  const unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 10000) {
    delay(500);
    Serial.print('.');
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    onWiFiConnected();
  } else {
    Serial.println("Wi-Fi not connected yet. Retrying in loop().");
  }

  Serial.println("DoseNest controller ready. Waiting for API commands.");
}

// ------------------------------------------------------------------- loop
void loop() {
  const unsigned long now = millis();
  updateSensors(now);

  if (WiFi.status() != WL_CONNECTED) {
    wasConnected = false;
    reconnectWiFi();
    updateDoseSession();
    return;
  }

  if (!wasConnected) onWiFiConnected();

  if (now - lastHeartbeatMs >= HEARTBEAT_INTERVAL_MS) {
    lastHeartbeatMs = now;
    sendHeartbeat();
  }

  if (now - lastStatusMs >= STATUS_INTERVAL_MS) {
    lastStatusMs = now;
    sendBoxStatus();
  }

  if (now - lastPollMs >= POLL_INTERVAL_MS) {
    lastPollMs = now;
    pollNextCommand();
  }

  updateDoseSession();
}
