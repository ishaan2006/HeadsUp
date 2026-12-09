#include <ArduinoBLE.h>
#include "BeltLogic.hpp"
#include "BuzzerPatterns.hpp"
#include "ButtonLogic.hpp"
#include "DoublePressLogic.hpp"
using namespace headsup;
const uint8_t TRIG_PIN=9, ECHO_PIN=10, BUZZER_PIN=4, BUTTON_PIN=2;
const int BUTTON_ACTIVE_LEVEL=HIGH;
const unsigned long SAMPLE_PERIOD_MS=75, ECHO_TIMEOUT_US=24000, CALIBRATION_TIMEOUT_MS=30000, ALERT_COOLDOWN_MS=2000;
const unsigned int BUZZER_HZ=2700;
const char* SERVICE_UUID="8b3f0001-6d2a-4c9e-9f31-6a8d2b7c4100";
BLEService beltService(SERVICE_UUID);
BLEByteCharacteristic stateCharacteristic("8b3f0002-6d2a-4c9e-9f31-6a8d2b7c4100", BLERead|BLENotify);
BLEByteCharacteristic buttonCharacteristic("8b3f0003-6d2a-4c9e-9f31-6a8d2b7c4100", BLENotify);
BLEUnsignedIntCharacteristic heartbeatCharacteristic("8b3f0004-6d2a-4c9e-9f31-6a8d2b7c4100", BLERead|BLENotify);
BeltLogic logic; ButtonLogic buttonLogic; DoublePressLogic pressLogic;
unsigned long bootMs,lastSampleMs,lastPrintMs,lastAlertMs,lastHeartbeatMs=0,buzzerPhaseMs=0;
bool muted=false,buzzerOn=false,toneOn=false; uint8_t beepIndex=0,lastBleState=255;
BLEDevice activeCentral;
bool wasConnected=false;
State lastAlertState=State::CALIBRATING;
State patternState=State::READY;float lastRawCm=0.0f;bool lastRawValid=false;headsup::RepeatPolicy repeatPolicy;
void setBuzzer(bool on){if(on)tone(BUZZER_PIN,BUZZER_HZ);else noTone(BUZZER_PIN);toneOn=on;}
uint8_t wireState(){ if(muted)return 4; switch(logic.state()){case State::READY:return 0;case State::POSSIBLE_NEAR_OBJECT:return 1;case State::POSSIBLE_FLOOR_CHANGE:return 2;default:return 3;} }
void startPattern(State s,unsigned long now){if(muted||!repeatPolicy.shouldSound(s,now))return;lastAlertMs=now;lastAlertState=s;patternState=s;buzzerOn=true;buzzerPhaseMs=now;beepIndex=0;setBuzzer(true);}
void serviceBuzzer(unsigned long now){if(!buzzerOn)return;const headsup::Rhythm r=headsup::rhythmFor(patternState);if(toneOn&&now-buzzerPhaseMs>=r.onMs){setBuzzer(false);buzzerPhaseMs=now;++beepIndex;}else if(!toneOn&&beepIndex<r.count&&now-buzzerPhaseMs>=r.offMs){setBuzzer(true);buzzerPhaseMs=now;}else if(!toneOn&&beepIndex>=r.count)buzzerOn=false;}
void emitFindObject(){buttonCharacteristic.writeValue((uint8_t)1);}
void serviceButton(unsigned long now){const ButtonEvent e=buttonLogic.update(digitalRead(BUTTON_PIN)==BUTTON_ACTIVE_LEVEL,now);if(e==ButtonEvent::SHORT_PRESS){const PressEvent p=pressLogic.release(now);if(p==PressEvent::FIND_OBJECT)emitFindObject();}else if(e==ButtonEvent::HOLD_CALIBRATE){pressLogic.hold();logic.restartCalibration();bootMs=now;startPattern(State::CALIBRATING,now);}const PressEvent delayed=pressLogic.update(now);if(delayed==PressEvent::SHORT_PRESS){muted=!muted;if(muted){buzzerOn=false;setBuzzer(false);}else startPattern(logic.state(),now);}}
void setup(){pinMode(TRIG_PIN,OUTPUT);pinMode(ECHO_PIN,INPUT);pinMode(BUZZER_PIN,OUTPUT);pinMode(BUTTON_PIN,INPUT);digitalWrite(TRIG_PIN,LOW);digitalWrite(BUZZER_PIN,LOW);Serial.begin(115200);bootMs=millis();buttonLogic.reset(digitalRead(BUTTON_PIN)==BUTTON_ACTIVE_LEVEL,bootMs);if(BLE.begin()){BLE.setLocalName("HeadsUp Belt");BLE.setAdvertisedService(beltService);beltService.addCharacteristic(stateCharacteristic);beltService.addCharacteristic(buttonCharacteristic);beltService.addCharacteristic(heartbeatCharacteristic);BLE.addService(beltService);stateCharacteristic.writeValue((uint8_t)3);buttonCharacteristic.writeValue((uint8_t)0);heartbeatCharacteristic.writeValue((uint32_t)0);BLE.advertise();}}
void loop(){const unsigned long now=millis();serviceButton(now);while(Serial.available()){const char command=(char)Serial.read();if(command=='q'){emitFindObject();Serial.println("INJECTED_FIND_OBJECT");}else if(command=='s'){if(wasConnected)Serial.print("BLE_CONNECTED,");if(wasConnected)Serial.println(activeCentral.address());else Serial.println("BLE_ADVERTISING");}}if(now-lastSampleMs>=SAMPLE_PERIOD_MS){lastSampleMs=now;digitalWrite(TRIG_PIN,LOW);delayMicroseconds(3);digitalWrite(TRIG_PIN,HIGH);delayMicroseconds(10);digitalWrite(TRIG_PIN,LOW);const unsigned long echo=pulseIn(ECHO_PIN,HIGH,ECHO_TIMEOUT_US);const bool valid=echo>0&&echo<ECHO_TIMEOUT_US;const State before=logic.state();lastRawValid=valid;lastRawCm=valid?echo/58.0f:0.0f;logic.update({valid,lastRawCm});if(logic.state()!=before||logic.state()==State::POSSIBLE_NEAR_OBJECT||logic.state()==State::POSSIBLE_FLOOR_CHANGE||logic.state()==State::UNCERTAIN)startPattern(logic.state(),now);if(logic.state()==State::CALIBRATING&&now-bootMs>=CALIBRATION_TIMEOUT_MS)logic.markUncertain();}serviceBuzzer(now);if(now-lastPrintMs>=250){lastPrintMs=now;Serial.print(now);Serial.print(',');if(lastRawValid)Serial.print(lastRawCm,1);else Serial.print("nan");Serial.print(',');Serial.print(logic.baselineCm(),1);Serial.print(',');Serial.print(logic.validFraction()*100.0f,0);Serial.print(',');Serial.print(BeltLogic::stateName(logic.state()));Serial.print(',');Serial.print(buttonLogic.pressed()?"PRESSED":"RELEASED");Serial.print(',');Serial.print(muted?1:0);Serial.print(',');Serial.println(wasConnected?1:0);}if(now-lastHeartbeatMs>=1000){lastHeartbeatMs=now;const uint32_t beat=(uint32_t)now;heartbeatCharacteristic.writeValue(beat);const uint8_t s=wireState();if(s!=lastBleState){stateCharacteristic.writeValue(s);lastBleState=s;}}BLEDevice central=BLE.central();if(central&& !wasConnected){activeCentral=central;wasConnected=true;Serial.print("BLE_CONNECTED,");Serial.println(central.address());}else if(!central&&wasConnected){Serial.println("BLE_DISCONNECTED");wasConnected=false;}BLE.poll();}
