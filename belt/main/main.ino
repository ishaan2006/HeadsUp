#include "BeltLogic.hpp"
#include "ButtonLogic.hpp"
#include "BuzzerPatterns.hpp"
using headsup::BeltLogic;
using headsup::ButtonEvent;
using headsup::ButtonLogic;
using headsup::State;
using headsup::Rhythm;
using headsup::rhythmFor;
using headsup::RepeatPolicy;

const uint8_t TRIG_PIN = 9, ECHO_PIN = 10, BUZZER_PIN = 4, BUTTON_PIN = 2;
const int BUTTON_ACTIVE_LEVEL = HIGH;  // Verify with diagnostic; change to LOW if observed.
const unsigned long SAMPLE_PERIOD_MS = 75, ECHO_TIMEOUT_US = 24000;
const unsigned long CALIBRATION_TIMEOUT_MS = 30000, ALERT_COOLDOWN_MS = 2000;
BeltLogic logic;
unsigned long bootMs, lastSampleMs, lastPrintMs, lastAlertMs;
unsigned long buzzerPhaseMs;
ButtonLogic buttonLogic;
bool muted = false, buzzerOn = false, toneOn = false;
const unsigned int BUZZER_HZ = 2700;  // 2.7 kHz square wave; sounded on the user's Grove buzzer (user-reported, tone test)
void setBuzzer(bool on) { if (on) tone(BUZZER_PIN, BUZZER_HZ); else noTone(BUZZER_PIN); toneOn = on; }
uint8_t beepIndex = 0;
State lastAlertState = State::CALIBRATING;
State patternState = State::READY;          // rhythm is fixed by the state that started the pattern
RepeatPolicy repeatPolicy;                  // a few fast repeats, then 15 s reminders (no continuous looping beep)
float lastRawCm = 0.0f;
bool lastRawValid = false;
void startPattern(State state, unsigned long now) {
  if (muted || !repeatPolicy.shouldSound(state, now)) return;
  lastAlertMs = now; lastAlertState = state; patternState = state; buzzerOn = true;
  buzzerPhaseMs = now; beepIndex = 0; setBuzzer(true);
}
// Test-only: play each alert rhythm once, blocking (~4 s). Triggered by sending 'p' over serial.
void patternDemo() {
  const State order[] = {State::READY, State::POSSIBLE_NEAR_OBJECT, State::POSSIBLE_FLOOR_CHANGE, State::UNCERTAIN};
  Serial.println("PATTERN_DEMO_START");
  for (State st : order) {
    const Rhythm r = rhythmFor(st);
    Serial.print("PATTERN_DEMO,"); Serial.println(BeltLogic::stateName(st));
    for (uint8_t i = 0; i < r.count; ++i) { tone(BUZZER_PIN, BUZZER_HZ); delay(r.onMs); noTone(BUZZER_PIN); delay(r.offMs); }
    delay(800);
  }
  Serial.println("PATTERN_DEMO_END");
}
void serviceBuzzer(unsigned long now) {
  if (!buzzerOn) return;
  const Rhythm r = rhythmFor(patternState);
  const uint16_t onMs = r.onMs, offMs = r.offMs; const uint8_t count = r.count;
  if (toneOn && now - buzzerPhaseMs >= onMs) {
    setBuzzer(false); buzzerPhaseMs = now; ++beepIndex;
  } else if (!toneOn && beepIndex < count && now - buzzerPhaseMs >= offMs) {
    setBuzzer(true); buzzerPhaseMs = now;
  } else if (!toneOn && beepIndex >= count) buzzerOn = false;
}
void serviceButton(unsigned long now) {
  const bool pressed = digitalRead(BUTTON_PIN) == BUTTON_ACTIVE_LEVEL;
  const ButtonEvent event = buttonLogic.update(pressed, now);
  if (event == ButtonEvent::SHORT_PRESS) {
    muted = !muted;
    if (muted) { buzzerOn = false; setBuzzer(false); }
    else startPattern(logic.state(), now);
  } else if (event == ButtonEvent::HOLD_CALIBRATE) {
    logic.restartCalibration(); bootMs = now;
    startPattern(State::CALIBRATING, now);
  }
}
void setup() {
  pinMode(TRIG_PIN, OUTPUT); pinMode(ECHO_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT); pinMode(BUTTON_PIN, INPUT);
  digitalWrite(TRIG_PIN, LOW); digitalWrite(BUZZER_PIN, LOW);
  Serial.begin(115200); while (!Serial && millis() < 3000) {}
  Serial.println("t_ms,raw_cm,baseline_cm,valid_pct,state,button,muted");
  bootMs = millis();
  buttonLogic.reset(digitalRead(BUTTON_PIN) == BUTTON_ACTIVE_LEVEL, bootMs);
}
void loop() {
  if (Serial.available() && Serial.read() == 'p') patternDemo();
  const unsigned long now = millis();
  serviceButton(now);
  if (now - lastSampleMs >= SAMPLE_PERIOD_MS) {
    lastSampleMs = now;
    digitalWrite(TRIG_PIN, LOW); delayMicroseconds(3);
    digitalWrite(TRIG_PIN, HIGH); delayMicroseconds(10); digitalWrite(TRIG_PIN, LOW);
    const unsigned long echoUs = pulseIn(ECHO_PIN, HIGH, ECHO_TIMEOUT_US);
    const bool valid = echoUs > 0 && echoUs < ECHO_TIMEOUT_US;
    const float cm = valid ? echoUs / 58.0f : 0.0f;
    lastRawCm = cm;
    lastRawValid = valid;
    const State before = logic.state();
    logic.update({valid, cm});
    const State current = logic.state();
    if (current != before || current == State::POSSIBLE_NEAR_OBJECT ||
        current == State::POSSIBLE_FLOOR_CHANGE || current == State::UNCERTAIN) startPattern(current, now);
    if (current == State::CALIBRATING && now - bootMs >= CALIBRATION_TIMEOUT_MS) logic.markUncertain();
  }
  if (now - lastPrintMs >= 250) {
    lastPrintMs = now;
    Serial.print(now); Serial.print(',');
    if (lastRawValid) Serial.print(lastRawCm, 1); else Serial.print("nan");
    Serial.print(','); Serial.print(logic.baselineCm(), 1); Serial.print(',');
    Serial.print(logic.validFraction() * 100.0f, 0); Serial.print(',');
    Serial.print(BeltLogic::stateName(logic.state())); Serial.print(',');
    Serial.print(buttonLogic.pressed() ? "PRESSED" : "RELEASED"); Serial.print(',');
    Serial.println(muted ? "1" : "0");
  }
  serviceBuzzer(now);
}
