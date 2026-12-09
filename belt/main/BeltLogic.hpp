#pragma once

#include <stdint.h>

namespace headsup {

enum class State : uint8_t {
  CALIBRATING,
  READY,
  POSSIBLE_NEAR_OBJECT,
  POSSIBLE_FLOOR_CHANGE,
  UNCERTAIN
};

struct Reading {
  bool valid;
  float cm;
};

// Pure state/filter logic. Hardware timing, button IO, and alerts live in the sketch.
class BeltLogic {
 public:
  static constexpr uint8_t kWindow = 5;
  static constexpr uint8_t kCalibrationReadings = 12;

  BeltLogic() { reset(); }

  void reset() {
    state_ = State::CALIBRATING;
    baseline_ = 0.0f;
    calibrationCount_ = 0;
    calibrationSum_ = 0.0f;
    validStreak_ = 0;
    missStreak_ = 0;
    recoveryStreak_ = 0;
    nearStreak_ = 0;
    farStreak_ = 0;
    windowCount_ = 0;
    windowNext_ = 0;
    validWindowCount_ = 0;
    validWindowNext_ = 0;
    for (uint8_t i = 0; i < kWindow; ++i) window_[i] = 0.0f;
    for (uint8_t i = 0; i < kWindow; ++i) validity_[i] = false;
  }

  void restartCalibration() { reset(); }
  void markUncertain() { state_ = State::UNCERTAIN; }

  State update(Reading reading) {
    pushValidity(reading.valid);
    if (!reading.valid || !(reading.cm > 0.0f)) {
      if (missStreak_ < 255) ++missStreak_;
      recoveryStreak_ = 0;
      validStreak_ = 0;
      nearStreak_ = 0;
      farStreak_ = 0;
      if (missStreak_ >= 3 || (validWindowCount_ >= 3 && validFraction() < 0.4f)) state_ = State::UNCERTAIN;
      else if (state_ == State::CALIBRATING && calibrationCount_ == 0) state_ = State::UNCERTAIN;
      return state_;
    }

    missStreak_ = 0;
    pushValid(reading.cm);
    ++validStreak_;
    if (state_ == State::UNCERTAIN) {
      if (recoveryStreak_ < 3) ++recoveryStreak_;
      if (recoveryStreak_ < 3) return state_;
      state_ = baseline_ > 0.0f ? State::READY : State::CALIBRATING;
    }
    if (baseline_ <= 0.0f) {
      // Reject implausible jumps during baseline collection against the running median.
      const float candidate = median();
      if (calibrationCount_ == 0 || (candidate > 0.0f && reading.cm >= candidate * 0.65f && reading.cm <= candidate * 1.55f)) {
        calibrationSum_ += reading.cm;
        ++calibrationCount_;
      } else {
        calibrationCount_ = 0;
        calibrationSum_ = 0.0f;
      }
      if (calibrationCount_ >= kCalibrationReadings) {
        baseline_ = calibrationSum_ / calibrationCount_;
        state_ = State::READY;
      } else {
        state_ = State::CALIBRATING;
      }
      return state_;
    }

    if (validStreak_ < 2 || windowCount_ < 3) return state_;
    const float filtered = median();
    if (filtered < baseline_ * 0.70f) {
      ++nearStreak_;
      farStreak_ = 0;
      if (nearStreak_ >= 3) state_ = State::POSSIBLE_NEAR_OBJECT;
    } else if (filtered > baseline_ * 1.30f) {
      ++farStreak_;
      nearStreak_ = 0;
      if (farStreak_ >= 3) state_ = State::POSSIBLE_FLOOR_CHANGE;
    } else {
      nearStreak_ = 0;
      farStreak_ = 0;
      state_ = validFraction() < 0.4f ? State::UNCERTAIN : State::READY;
    }
    return state_;
  }

  State state() const { return state_; }
  float baselineCm() const { return baseline_; }
  float filteredCm() const { return median(); }
  float validFraction() const {
    return validWindowCount_ == 0 ? 0.0f : static_cast<float>(validWindowCount_) / kWindow;
  }

  static const char* stateName(State state) {
    switch (state) {
      case State::CALIBRATING: return "CALIBRATING";
      case State::READY: return "READY";
      case State::POSSIBLE_NEAR_OBJECT: return "POSSIBLE_NEAR_OBJECT";
      case State::POSSIBLE_FLOOR_CHANGE: return "POSSIBLE_FLOOR_CHANGE";
      case State::UNCERTAIN: return "UNCERTAIN";
    }
    return "UNCERTAIN";
  }

 private:
  void pushValid(float cm) {
    window_[windowNext_] = cm;
    windowNext_ = (windowNext_ + 1) % kWindow;
    if (windowCount_ < kWindow) ++windowCount_;
  }
  void pushValidity(bool valid) {
    if (validity_[validWindowNext_] && validWindowCount_ > 0) --validWindowCount_;
    validity_[validWindowNext_] = valid;
    if (valid) ++validWindowCount_;
    validWindowNext_ = (validWindowNext_ + 1) % kWindow;
  }
  float median() const {
    if (windowCount_ == 0) return 0.0f;
    float values[kWindow];
    for (uint8_t i = 0; i < windowCount_; ++i) values[i] = window_[i];
    for (uint8_t i = 1; i < windowCount_; ++i) {
      float value = values[i];
      int8_t j = static_cast<int8_t>(i) - 1;
      while (j >= 0 && values[j] > value) { values[j + 1] = values[j]; --j; }
      values[j + 1] = value;
    }
    return values[windowCount_ / 2];
  }

  State state_;
  float baseline_;
  uint8_t calibrationCount_;
  float calibrationSum_;
  uint8_t validStreak_, missStreak_, recoveryStreak_, nearStreak_, farStreak_;
  float window_[kWindow];
  uint8_t windowCount_, windowNext_;
  bool validity_[kWindow];
  uint8_t validWindowCount_, validWindowNext_;
};

}  // namespace headsup
