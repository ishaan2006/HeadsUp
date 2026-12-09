#pragma once
#include <stdint.h>
#include "BeltLogic.hpp"
namespace headsup {
// Alert rhythms differ by rhythm, not pitch (plan section 6). Durations in ms.
struct Rhythm { uint16_t onMs, offMs; uint8_t count; };
inline Rhythm rhythmFor(State s) {
  if (s == State::POSSIBLE_NEAR_OBJECT) return {65, 70, 3};
  if (s == State::POSSIBLE_FLOOR_CHANGE) return {450, 150, 1};
  if (s == State::UNCERTAIN) return {75, 260, 2};
  if (s == State::READY) return {70, 100, 2};
  return {90, 110, 2};
}
// Repeat policy for one continuing episode of the same state: a few fast repeats, then slow reminders.
struct RepeatPolicy {
  static constexpr uint8_t kMaxFastRepeats = 3;
  static constexpr uint32_t kCooldownMs = 2000, kReminderMs = 15000;
  State lastState = State::CALIBRATING; uint32_t lastMs = 0; uint8_t repeats = 0; bool any = false;
  // Returns true when an alert for `state` should sound now.
  bool shouldSound(State state, uint32_t now) {
    if (any && state == lastState) {
      const uint32_t gap = repeats < kMaxFastRepeats ? kCooldownMs : kReminderMs;
      if (now - lastMs < gap) return false;
      if (repeats < 255) ++repeats;
    } else {
      repeats = 1;
    }
    any = true; lastState = state; lastMs = now; return true;
  }
};
}  // namespace headsup
