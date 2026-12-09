// HeadsUp belt wiring diagnostic. Check labels and polarity on hardware before connection.
// HC-SR04: TRIG D9, ECHO D10; Grove buzzer signal D4; button signal D2.
const uint8_t TRIG_PIN = 9, ECHO_PIN = 10, BUZZER_PIN = 4, BUTTON_PIN = 2;
const unsigned long ECHO_TIMEOUT_US = 24000UL, SAMPLE_PERIOD_MS = 75UL;
unsigned long lastSampleMs = 0;
int lastButton = -1;

void setup() {
  pinMode(TRIG_PIN, OUTPUT); pinMode(ECHO_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT); pinMode(BUTTON_PIN, INPUT);
  digitalWrite(TRIG_PIN, LOW); digitalWrite(BUZZER_PIN, LOW);
  Serial.begin(115200);
  while (!Serial && millis() < 3000) {}
  Serial.println("t_ms,echo_us,range_cm,status");
  Serial.println("Send b + newline for a short buzzer test; press button to report raw level.");
}

void loop() {
  if (Serial.available()) {
    const int c = Serial.read();
    if (c == 'b') {               // steady level: only sounds on a self-oscillating (active) buzzer
      digitalWrite(BUZZER_PIN, HIGH); delay(300); digitalWrite(BUZZER_PIN, LOW);
      Serial.println("BUZZER_TEST_SENT,level_300ms");
    } else if (c == 't') {        // 2.7 kHz square wave: sounds on a passive piezo buzzer
      tone(BUZZER_PIN, 2700, 300); delay(350);
      Serial.println("BUZZER_TEST_SENT,tone_2700Hz_300ms");
    }
  }
  const int button = digitalRead(BUTTON_PIN);
  if (button != lastButton) {
    Serial.print("BUTTON_LEVEL,"); Serial.print(millis()); Serial.print(','); Serial.println(button);
    lastButton = button;
  }
  const unsigned long now = millis();
  if (now - lastSampleMs < SAMPLE_PERIOD_MS) return;
  lastSampleMs = now;
  digitalWrite(TRIG_PIN, LOW); delayMicroseconds(3);
  digitalWrite(TRIG_PIN, HIGH); delayMicroseconds(10); digitalWrite(TRIG_PIN, LOW);
  const unsigned long echoUs = pulseIn(ECHO_PIN, HIGH, ECHO_TIMEOUT_US);
  Serial.print(now); Serial.print(','); Serial.print(echoUs); Serial.print(',');
  if (echoUs == 0) Serial.println("0,NO_ECHO");
  else { Serial.print(echoUs / 58.0f, 1); Serial.println(",VALID"); }
}
