#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <ESP32Servo.h>
#include <WebServer.h>
#include <HTTPClient.h>
#include "secrets.h"
// =====================================
// 1) إعدادات الواي فاي (للبوردة الحقيقية)
// =====================================
const char* ssid     = DOSENEST_WIFI_SSID;
const char* password = DOSENEST_WIFI_PASSWORD;
// =====================================
// 2) إعدادات الـ REST API (DoseNest)
// =====================================
const char* BASE_URL         = "https://dose-nest-api.cloider.app";
const char* DEVICE_API_KEY = DOSENEST_DEVICE_API_KEY;
const char* FIRMWARE_VERSION = "1.0.0";

const unsigned long API_HEARTBEAT_INTERVAL_MS = 25000; // كل 25 ثانية للبوردة الحقيقية
const unsigned long API_POLL_INTERVAL_MS      = 5000;  // كل 5 ثواني
const unsigned long WIFI_RETRY_INTERVAL_MS    = 10000; // إعادة محاولة الواي فاي كل 10 ثواني

unsigned long lastApiHeartbeatTime = 0;
unsigned long lastApiPollTime      = 0;
unsigned long lastWifiAttemptTime  = 0;
long lastExecutedCommandId         = -1;

// =====================================
// 3) سيرفر محلي على نفس شبكة الواي فاي
// =====================================
WebServer server(80);

// =====================================
// بنات الهاردوير
// =====================================
const int SERVO_PINS[3]     = {13, 12, 14};
const int GREEN_LED_PINS[3] = {26, 33, 27};
const int RED_LED_PINS[3]   = {25, 32, 23};

const int TRIG_PIN   = 5;
const int ECHO_PIN   = 18;
const int BUZZER_PIN = 19;

const int BUZZER_FREQUENCY = 2000;
const int ANGLE_CLOSED     = 0;
const int ANGLE_OPEN       = 90;
const float HAND_DISTANCE_CM = 20.0;
const float MAX_DISTANCE_CM = 400.0;

const unsigned long CHECK_WINDOW_MS    = 8000;
const unsigned long BUZZER_DURATION_MS = 10000; // مدة الرنة المتواصلة

Servo drawers[3];
const char* boxLedStatus[3] = {"OFF", "OFF", "OFF"};
const char* boxLockStatus[3] = {"LOCKED", "LOCKED", "LOCKED"};
float latestDistanceCm = 999.0;
bool sensorAvailable = false;
bool handDetected = false;

// =====================================
// دوال مساعدة لقراءة JSON بدون مكتبات خارجية
// =====================================
long extractJsonLong(const String& json, const char* key, long fallback = -1) {
  String pattern = "\"" + String(key) + "\":";
  int idx = json.indexOf(pattern);
  if (idx == -1) return fallback;
  idx += pattern.length();
  while (idx < (int)json.length() && (json[idx] == ' ' || json[idx] == '\t')) idx++;
  if (idx >= (int)json.length() || (!isDigit(json[idx]) && json[idx] != '-')) return fallback;
  return json.substring(idx).toInt();
}

String extractJsonString(const String& json, const char* key) {
  String pattern = "\"" + String(key) + "\":";
  int idx = json.indexOf(pattern);
  if (idx == -1) return "";
  idx += pattern.length();
  while (idx < (int)json.length() && (json[idx] == ' ' || json[idx] == '\t')) idx++;
  if (idx >= (int)json.length() || json[idx] != '\"') return "";
  idx++;
  int endIdx = json.indexOf('\"', idx);
  if (endIdx == -1) return "";
  return json.substring(idx, endIdx);
}

// =====================================
// الاتصال بالواي فاي (بدون تعليق)
// =====================================
void connectWiFi() {
  if (WiFi.status() == WL_CONNECTED) return;

  unsigned long now = millis();
  if (lastWifiAttemptTime != 0 && now - lastWifiAttemptTime < WIFI_RETRY_INTERVAL_MS) {
    return;
  }
  lastWifiAttemptTime = now;

  Serial.print("Connecting to WiFi: ");
  Serial.println(ssid);

  WiFi.disconnect(true);
  delay(100);
  WiFi.mode(WIFI_STA);
  WiFi.begin(ssid, password);

  unsigned long startAttempt = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - startAttempt < 12000) {
    delay(500);
    Serial.print(".");
  }

  if (WiFi.status() == WL_CONNECTED) {
    Serial.println("\nWiFi Connected!");
    Serial.print("IP Address: ");
    Serial.println(WiFi.localIP());
  } else {
    Serial.println("\nWiFi Connection Failed! Will retry...");
  }
}

// =====================================
// دوال الـ REST API للتواصل مع تطبيق DoseNest
// =====================================
bool beginApiRequest(WiFiClientSecure& client, HTTPClient& http, const String& path) {
  client.setInsecure();
  String url = String(BASE_URL) + path;
  if (!http.begin(client, url)) return false;

  http.setReuse(false);
  http.setConnectTimeout(10000);
  http.setTimeout(15000);
  http.addHeader("X-API-KEY", DEVICE_API_KEY);
  http.addHeader("Accept", "application/json");
  return true;
}

void sendBoxStatus() {
  if (WiFi.status() != WL_CONNECTED) return;
  if (String(DEVICE_API_KEY) == "YOUR_DEVICE_API_KEY") return;

  String payload = "{\"boxes\":[";
  for (int i = 0; i < 3; i++) {
    if (i > 0) payload += ",";
    payload += "{\"box_number\":" + String(i + 1) +
               ",\"led_status\":\"" + String(boxLedStatus[i]) +
               "\",\"lock_status\":\"" + String(boxLockStatus[i]) +
               "\",\"sensor_status\":\"" +
               String(sensorAvailable ? "AVAILABLE" : "UNAVAILABLE") +
               "\",\"hand_sensor_status\":\"" +
               String(handDetected ? "DETECTED" : "CLEAR") +
               "\",\"distance_sensor_status\":\"" +
               String(sensorAvailable ? "OK" : "UNAVAILABLE") + "\",\"distance_cm\":";
    payload += sensorAvailable ? String(latestDistanceCm, 1) : "null";
    payload += "}";
  }
  payload += "]}";

  WiFiClientSecure client;
  HTTPClient http;
  if (!beginApiRequest(client, http, "/api/device/boxes/status")) return;
  http.setConnectTimeout(3000);
  http.setTimeout(5000);
  http.addHeader("Content-Type", "application/json");
  const int code = http.POST(payload);
  Serial.printf("Box status update -> HTTP %d\n", code);
  http.end();
  client.stop();
}

void sendApiHeartbeat() {
  if (WiFi.status() != WL_CONNECTED) return;

  String payload = "{\"firmware_version\":\"" + String(FIRMWARE_VERSION) +
                   "\",\"uptime_seconds\":" + String(millis() / 1000) + "}";

  for (int attempt = 1; attempt <= 2; attempt++) {
    WiFiClientSecure client;
    HTTPClient http;
    if (!beginApiRequest(client, http, "/api/device/heartbeat")) {
      Serial.println("API Heartbeat: Could not start request");
      continue;
    }

    http.addHeader("Content-Type", "application/json");
    int httpCode = http.POST(payload);
    http.end();
    client.stop();

    if (httpCode >= 200 && httpCode < 300) {
      Serial.printf("API Heartbeat Sent! (HTTP %d)\n", httpCode);
      return;
    } else {
      Serial.printf("API Heartbeat Attempt %d Error: %d\n", attempt, httpCode);
      delay(500);
    }
  }
}

void keepHeartbeatAlive() {
  unsigned long now = millis();
  if (now - lastApiHeartbeatTime >= API_HEARTBEAT_INTERVAL_MS) {
    lastApiHeartbeatTime = now;
    sendApiHeartbeat();
  }
}

void acknowledgeCommand(long commandId, int boxId, bool ok) {
  if (WiFi.status() != WL_CONNECTED) return;

  WiFiClientSecure client;
  HTTPClient http;
  String path = "/api/device/commands/" + String(commandId) + "/complete";
  if (!beginApiRequest(client, http, path)) return;

  http.addHeader("Content-Type", "application/json");
  String payload = "{\"status\":\"" + String(ok ? "executed" : "failed") +
                   "\",\"box_id\":" + String(boxId) + "}";

  int httpCode = http.POST(payload);
  Serial.printf("ACK Command %ld -> HTTP %d\n", commandId, httpCode);
  http.end();
  client.stop();
}

void pollNextCommand() {
  if (WiFi.status() != WL_CONNECTED) return;

  WiFiClientSecure client;
  HTTPClient http;
  if (!beginApiRequest(client, http, "/api/device/commands/next")) return;

  int httpCode = http.GET();
  if (httpCode != 200) {
    if (httpCode < 0) {
      Serial.printf("Poll Error: %d\n", httpCode);
    }
    http.end();
    client.stop();
    return;
  }

  String response = http.getString();
  http.end();
  client.stop();

  if (response.indexOf("\"success\":true") == -1 &&
      response.indexOf("\"success\": true") == -1) {
    return;
  }

  long commandId = extractJsonLong(response, "command_id", -1);
  if (commandId < 0 || commandId == lastExecutedCommandId) return;

  int boxNumber = (int)extractJsonLong(response, "box_number", 0);
  int boxId     = (int)extractJsonLong(response, "box_id", boxNumber);
  String action = extractJsonString(response, "action");

  if (action == "OPEN" && boxNumber >= 1 && boxNumber <= 3) {
    lastExecutedCommandId = commandId;
    runBoxDoseScenario(boxNumber - 1, "App API Command");
    acknowledgeCommand(commandId, boxId, true);
  } else if ((action == "CLOSE" || action == "LOCK") && boxNumber >= 1 && boxNumber <= 3) {
    lastExecutedCommandId = commandId;
    int idx = boxNumber - 1;
    drawers[idx].write(ANGLE_CLOSED);
    digitalWrite(GREEN_LED_PINS[idx], LOW);
    digitalWrite(RED_LED_PINS[idx], LOW);
    noTone(BUZZER_PIN);
    boxLedStatus[idx] = "OFF";
    boxLockStatus[idx] = "LOCKED";
    Serial.printf("Box %d -> CLOSED by App Command!\n", boxNumber);
    acknowledgeCommand(commandId, boxId, true);
    sendBoxStatus();
  } else {
    acknowledgeCommand(commandId, boxId, false);
  }
}

// =====================================
// تشغيل السيرفر المحلي للتواصل المباشر
// =====================================
void setupLocalServer() {
  server.on("/status", []() {
    String json = "{\"status\":\"online\",\"ip\":\"" + WiFi.localIP().toString() + "\",\"uptime\":" + String(millis() / 1000) + "}";
    server.send(200, "application/json", json);
  });

  server.on("/test", []() {
    if (server.hasArg("box")) {
      int idx = server.arg("box").toInt();
      if (idx >= 0 && idx < 3) {
        server.send(200, "application/json", "{\"ok\":true,\"box\":" + String(idx + 1) + "}");
        runBoxDoseScenario(idx, "App Triggered");
        return;
      }
    }
    server.send(400, "application/json", "{\"ok\":false,\"error\":\"Invalid box index (0-2)\"}");
  });

  server.begin();
  Serial.println("Local WebServer started! Open http://" + WiFi.localIP().toString() + "/status");
}

// =====================================
// قراءة المسافة
// =====================================
float readDistanceCm() {
  digitalWrite(TRIG_PIN, LOW);
  delayMicroseconds(2);
  digitalWrite(TRIG_PIN, HIGH);
  delayMicroseconds(10);
  digitalWrite(TRIG_PIN, LOW);

  long duration = pulseIn(ECHO_PIN, HIGH, 30000);
  if (duration == 0) {
    sensorAvailable = false;
    handDetected = false;
    latestDistanceCm = 999.0;
    return latestDistanceCm;
  }

  const float distance = (duration * 0.0343f) / 2.0f;
  sensorAvailable = distance > 0.0 && distance < MAX_DISTANCE_CM;
  latestDistanceCm = sensorAvailable ? distance : 999.0;
  handDetected = sensorAvailable && distance < HAND_DISTANCE_CM;
  return latestDistanceCm;
}

// =====================================
// التحكم في اللمبات
// =====================================
void setAllLeds(bool greenState, bool redState) {
  for (int i = 0; i < 3; i++) {
    digitalWrite(GREEN_LED_PINS[i], greenState ? HIGH : LOW);
    digitalWrite(RED_LED_PINS[i], redState ? HIGH : LOW);
  }
}

void resetAllIndicators() {
  setAllLeds(false, false);
  noTone(BUZZER_PIN);
}

// =====================================
// تشغيل سيناريو الجرعة (رنة بازر متواصلة بدون تقطيع)
// =====================================
void runBoxDoseScenario(int boxIndex, const char* medName) {
  int boxNum = boxIndex + 1;

  Serial.println("=========================================");
  Serial.printf("Dose Time -> Box %d (%s)\n", boxNum, medName);

  digitalWrite(RED_LED_PINS[boxIndex], LOW);
  digitalWrite(GREEN_LED_PINS[boxIndex], HIGH);
  drawers[boxIndex].write(ANGLE_OPEN);
  boxLedStatus[boxIndex] = "GREEN";
  boxLockStatus[boxIndex] = "UNLOCKED";
  sendBoxStatus();

  bool taken = false;
  unsigned long startTime = millis();

  while (millis() - startTime < CHECK_WINDOW_MS) {
    keepHeartbeatAlive();
    float dist = readDistanceCm();
    Serial.printf("Box %d | Distance: %.1f cm\n", boxNum, dist);

    if (dist > 0 && dist < HAND_DISTANCE_CM) {
      taken = true;
      break;
    }
    delay(300);
  }

  if (taken) {
    Serial.printf("Box %d -> TAKEN on time! Closing drawer...\n", boxNum);
    delay(1500);
    drawers[boxIndex].write(ANGLE_CLOSED);
    digitalWrite(GREEN_LED_PINS[boxIndex], LOW);
    boxLedStatus[boxIndex] = "OFF";
    boxLockStatus[boxIndex] = "LOCKED";
    sendBoxStatus();
    noTone(BUZZER_PIN);
    return;
  }

  Serial.printf("Box %d -> LATE! Switching to RED LED + Continuous Buzzer.\n", boxNum);
  digitalWrite(GREEN_LED_PINS[boxIndex], LOW);
  digitalWrite(RED_LED_PINS[boxIndex], HIGH);
  boxLedStatus[boxIndex] = "RED";
  sendBoxStatus();

  unsigned long buzzStart = millis();
  tone(BUZZER_PIN, BUZZER_FREQUENCY); // يبدأ الرن المتواصل

  while (millis() - buzzStart < BUZZER_DURATION_MS) {
    float dist = readDistanceCm();
    if (dist > 0 && dist < HAND_DISTANCE_CM) {
      taken = true;
      break;
    }
    delay(200);
  }

  noTone(BUZZER_PIN); // يقف بس لو أخد الدواء أو الوقت خلص

  if (taken) {
    Serial.printf("Box %d -> TAKEN during alarm! Closing drawer...\n", boxNum);
    delay(1200);
    drawers[boxIndex].write(ANGLE_CLOSED);
    digitalWrite(RED_LED_PINS[boxIndex], LOW);
    boxLedStatus[boxIndex] = "OFF";
    boxLockStatus[boxIndex] = "LOCKED";
    sendBoxStatus();
  } else {
    boxLockStatus[boxIndex] = "UNLOCKED";
    sendBoxStatus();
    Serial.printf("Box %d -> MISSED! Red LED stays ON, drawer left open.\n", boxNum);
  }
}

// =====================================
// SETUP
// =====================================
void setup() {
  Serial.begin(115200);

  pinMode(TRIG_PIN, OUTPUT);
  pinMode(ECHO_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT);

  for (int i = 0; i < 3; i++) {
    pinMode(GREEN_LED_PINS[i], OUTPUT);
    pinMode(RED_LED_PINS[i], OUTPUT);
  }

  resetAllIndicators();
  connectWiFi();

  if (WiFi.status() == WL_CONNECTED) {
    setupLocalServer();
    lastApiHeartbeatTime = millis();
    sendApiHeartbeat();
  }

  for (int i = 0; i < 3; i++) {
    drawers[i].setPeriodHertz(50);
    drawers[i].attach(SERVO_PINS[i], 500, 2400);
    drawers[i].write(ANGLE_CLOSED);
  }

  Serial.println("LED Self-Check: GREEN ON...");
  setAllLeds(true, false);
  delay(1200);

  Serial.println("LED Self-Check: RED ON...");
  setAllLeds(false, true);
  delay(1200);

  resetAllIndicators();
  for (int i = 0; i < 3; i++) {
    boxLedStatus[i] = "OFF";
    boxLockStatus[i] = "LOCKED";
  }
  sendBoxStatus();
  Serial.println("System Ready & Listening for Flutter App (Local + API)!");
}

// =====================================
// LOOP
// =====================================
void loop() {
  if (WiFi.status() != WL_CONNECTED) {
    connectWiFi();
    return;
  }

  server.handleClient();

  unsigned long now = millis();

  // إرسال طلب واحد فقط في كل دورة لتجنب Poll Error: -1
  if (now - lastApiHeartbeatTime >= API_HEARTBEAT_INTERVAL_MS) {
    lastApiHeartbeatTime = now;
    sendApiHeartbeat();
  } else if (now - lastApiPollTime >= API_POLL_INTERVAL_MS) {
    lastApiPollTime = now;
    pollNextCommand();
  }
}
