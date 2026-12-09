#pragma once
#include <stdint.h>

namespace headsup {

enum class ButtonEvent : uint8_t { NONE, SHORT_PRESS, HOLD_CALIBRATE };

// Time-based debounce and press classification with no Arduino dependencies.
class ButtonLogic {
 public:
  static constexpr uint32_t kDebounceMs = 35;
  static constexpr uint32_t kHoldMs = 3000;

  ButtonLogic() : candidate_(false), stable_(false), holdSent_(false),
                  candidateSince_(0), pressedSince_(0) {}

  void reset(bool pressed, uint32_t now) {
    candidate_ = stable_ = pressed;
    holdSent_ = false;
    candidateSince_ = now;
    pressedSince_ = now;
  }

  ButtonEvent update(bool electricalPressed, uint32_t now) {
    if (electricalPressed != candidate_) {
      candidate_ = electricalPressed;
      candidateSince_ = now;
    }
    if (candidate_ != stable_ && elapsed(now, candidateSince_) >= kDebounceMs) {
      stable_ = candidate_;
      if (stable_) {
        pressedSince_ = now;
        holdSent_ = false;
      } else if (!holdSent_) {
        return ButtonEvent::SHORT_PRESS;
      }
    }
    if (stable_ && !holdSent_ && elapsed(now, pressedSince_) >= kHoldMs) {
      holdSent_ = true;
      return ButtonEvent::HOLD_CALIBRATE;
    }
    return ButtonEvent::NONE;
  }

  bool pressed() const { return stable_; }

 private:
  static uint32_t elapsed(uint32_t now, uint32_t then) { return now - then; }
  bool candidate_, stable_, holdSent_;
  uint32_t candidateSince_, pressedSince_;
};

}  // namespace headsup
