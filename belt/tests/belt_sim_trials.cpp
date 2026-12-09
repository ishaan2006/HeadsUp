// SIMULATED trials (synthetic distance sequences through the real BeltLogic/ButtonLogic). Not device evidence.
#include "../main/BeltLogic.hpp"
#include "../main/ButtonLogic.hpp"
#include "../main/BuzzerPatterns.hpp"
#include <cmath>
#include <cstdint>
#include <cstdio>
using namespace headsup;

static uint32_t rng = 12345;
static float jitter(float amp) { rng = rng * 1664525u + 1013904223u; return ((rng >> 8) / 16777216.0f * 2.0f - 1.0f) * amp; }
static int fails = 0;
#define CHECK(name, cond) do { bool ok_ = (cond); std::printf("%-58s %s\n", name, ok_ ? "ok" : "FAIL"); if (!ok_) ++fails; } while (0)

int main() {
  // B1-sim: 60 s flat floor at 136 cm, +-1.5 cm noise, 2% single-sample dropouts, 80 ms cadence.
  {
    BeltLogic l; for (int i = 0; i < BeltLogic::kCalibrationReadings; ++i) l.update({true, 136.0f + jitter(1.5f)});
    int floorChange = 0, near = 0, uncertain = 0, total = 750;
    for (int i = 0; i < total; ++i) {
      const bool drop = (i % 50) == 17;
      const State s = l.update(drop ? Reading{false, 0.0f} : Reading{true, 136.0f + jitter(1.5f)});
      floorChange += s == State::POSSIBLE_FLOOR_CHANGE; near += s == State::POSSIBLE_NEAR_OBJECT; uncertain += s == State::UNCERTAIN;
    }
    std::printf("B1-sim flat 60 s: floorChange=%d near=%d uncertain=%d of %d samples\n", floorChange, near, uncertain, total);
    CHECK("B1-sim no false floor-change on noisy flat floor", floorChange == 0);
    CHECK("B1-sim no false near-object on noisy flat floor", near == 0);
  }
  // Single outlier spikes must not trigger.
  {
    BeltLogic l; for (int i = 0; i < 12; ++i) l.update({true, 100.0f});
    bool any = false; for (int i = 0; i < 40; ++i) { const State s = l.update({true, (i % 9 == 4) ? 220.0f : 100.0f}); any |= s == State::POSSIBLE_FLOOR_CHANGE; }
    CHECK("isolated long outliers do not raise floor-change", !any);
  }
  // B2-sim: static step-like geometry -> persistent long VALID range (1.45x baseline), then recovery.
  {
    BeltLogic l; for (int i = 0; i < 12; ++i) l.update({true, 100.0f});
    State s = State::READY; for (int i = 0; i < 20; ++i) s = l.update({true, 145.0f});
    CHECK("B2-sim persistent long valid range -> POSSIBLE_FLOOR_CHANGE", s == State::POSSIBLE_FLOOR_CHANGE);
    for (int i = 0; i < 20; ++i) s = l.update({true, 100.0f});
    CHECK("B2-sim returns to READY after floor returns", s == State::READY);
  }
  // B3-sim: missing echoes -> UNCERTAIN, never floor-change.
  {
    BeltLogic l; for (int i = 0; i < 12; ++i) l.update({true, 100.0f});
    bool floor = false; State s = State::READY;
    for (int i = 0; i < 30; ++i) { s = l.update({false, 0.0f}); floor |= s == State::POSSIBLE_FLOOR_CHANGE; }
    CHECK("B3-sim missing echoes -> UNCERTAIN", s == State::UNCERTAIN);
    CHECK("B3-sim missing echoes never claim floor change", !floor);
  }
  // Near object.
  {
    BeltLogic l; for (int i = 0; i < 12; ++i) l.update({true, 100.0f});
    State s = State::READY; for (int i = 0; i < 12; ++i) s = l.update({true, 40.0f});
    CHECK("near object (40 cm vs 100 cm baseline) -> POSSIBLE_NEAR_OBJECT", s == State::POSSIBLE_NEAR_OBJECT);
  }
  // B4-sim: hold button 3.2 s -> HOLD_CALIBRATE; short press -> SHORT_PRESS only.
  {
    ButtonLogic b; b.reset(false, 0); ButtonEvent e = ButtonEvent::NONE; bool hold = false, shortp = false;
    for (uint32_t t = 100; t <= 3400; t += 20) { e = b.update(true, t); hold |= e == ButtonEvent::HOLD_CALIBRATE; shortp |= e == ButtonEvent::SHORT_PRESS; }
    for (uint32_t t = 3420; t <= 3700; t += 20) { e = b.update(false, t); hold |= e == ButtonEvent::HOLD_CALIBRATE; shortp |= e == ButtonEvent::SHORT_PRESS; }
    CHECK("B4-sim 3.3 s hold -> HOLD_CALIBRATE and no mute toggle", hold && !shortp);
    ButtonLogic b2; b2.reset(false, 0); bool s2 = false, h2 = false;
    for (uint32_t t = 100; t <= 300; t += 20) { e = b2.update(true, t); s2 |= e == ButtonEvent::SHORT_PRESS; h2 |= e == ButtonEvent::HOLD_CALIBRATE; }
    for (uint32_t t = 320; t <= 600; t += 20) { e = b2.update(false, t); s2 |= e == ButtonEvent::SHORT_PRESS; h2 |= e == ButtonEvent::HOLD_CALIBRATE; }
    CHECK("B4-sim 0.2 s press -> SHORT_PRESS only", s2 && !h2);
    BeltLogic l; for (int i = 0; i < 12; ++i) l.update({true, 100.0f});
    l.restartCalibration(); for (int i = 0; i < 12; ++i) l.update({true, 80.0f});
    CHECK("B4-sim recalibration adopts the new baseline (80 cm)", std::fabs(l.baselineCm() - 80.0f) < 0.5f && l.state() == State::READY);
  }
  // Repeat policy: a 60 s continuous UNCERTAIN episode must not beep continuously.
  {
    RepeatPolicy p; int sounds = 0;
    for (uint32_t t = 0; t <= 60000; t += 75) sounds += p.shouldSound(State::UNCERTAIN, t);
    std::printf("repeat policy: %d alerts in a continuous 60 s UNCERTAIN episode\n", sounds);
    CHECK("continuous state: 3 fast alerts then 15 s reminders (<= 7 in 60 s)", sounds >= 4 && sounds <= 7);
    RepeatPolicy q; q.shouldSound(State::UNCERTAIN, 0);
    CHECK("a different state alerts immediately", q.shouldSound(State::POSSIBLE_NEAR_OBJECT, 100));
    const Rhythm n = rhythmFor(State::POSSIBLE_NEAR_OBJECT), u = rhythmFor(State::UNCERTAIN), f = rhythmFor(State::POSSIBLE_FLOOR_CHANGE);
    CHECK("rhythms distinguishable (near 3 short, uncertain 2 spaced, floor 1 long)", n.count == 3 && u.count == 2 && u.offMs > n.offMs && f.count == 1 && f.onMs > 300);
  }
  std::printf("%s (%d failures)\n", fails ? "SIM FAILED" : "all simulated belt trials passed", fails);
  return fails ? 1 : 0;
}
