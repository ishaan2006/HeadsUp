#pragma once
#include <stdint.h>

namespace headsup {
enum class PressEvent : uint8_t { NONE, SHORT_PRESS, FIND_OBJECT, HOLD_CALIBRATE };

// Debounced electrical edges are supplied by ButtonLogic. Shorts are delayed until
// the double-press window expires, so a double can never also toggle mute.
class DoublePressLogic {
 public:
  static constexpr uint32_t kWindowMs = 600;
  PressEvent release(uint32_t now) {
    if (held_) { held_ = false; return PressEvent::NONE; }
    if (pending_ && elapsed(now, firstRelease_) <= kWindowMs) {
      pending_ = false;
      return PressEvent::FIND_OBJECT;
    }
    if (pending_) { pending_ = false; pendingShort_ = true; }
    pending_ = true; firstRelease_ = now;
    return PressEvent::NONE;
  }
  PressEvent hold() { held_ = true; pending_ = false; pendingShort_ = false; return PressEvent::HOLD_CALIBRATE; }
  PressEvent update(uint32_t now) {
    if (pendingShort_) { pendingShort_ = false; return PressEvent::SHORT_PRESS; }
    if (pending_ && elapsed(now, firstRelease_) > kWindowMs) {
      pending_ = false; return PressEvent::SHORT_PRESS;
    }
    return PressEvent::NONE;
  }
  void reset() { pending_ = pendingShort_ = held_ = false; firstRelease_ = 0; }
 private:
  static uint32_t elapsed(uint32_t now, uint32_t then) { return now - then; }
  bool pending_ = false, pendingShort_ = false, held_ = false;
  uint32_t firstRelease_ = 0;
};
}
