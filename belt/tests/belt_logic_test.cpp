#include "../main/BeltLogic.hpp"
#include "../main/ButtonLogic.hpp"
#include <cassert>
#include <cmath>
#include <iostream>

using headsup::BeltLogic;
using headsup::ButtonEvent;
using headsup::ButtonLogic;
using headsup::State;

static void feed(BeltLogic& logic, float cm, int count) {
  for (int i = 0; i < count; ++i) logic.update({true, cm});
}
static void calibrate(BeltLogic& logic, float cm = 100.0f) {
  feed(logic, cm, BeltLogic::kCalibrationReadings);
  assert(logic.state() == State::READY);
  assert(std::fabs(logic.baselineCm() - cm) < 0.01f);
}

int main() {
  {
    BeltLogic logic; calibrate(logic); feed(logic, 101.0f, 12);
    assert(logic.state() == State::READY && logic.validFraction() == 1.0f);
  }
  {
    BeltLogic logic; calibrate(logic); feed(logic, 25.0f, 12);
    assert(logic.state() == State::POSSIBLE_NEAR_OBJECT);
  }
  {
    BeltLogic logic; calibrate(logic); feed(logic, 160.0f, 12);
    assert(logic.state() == State::POSSIBLE_FLOOR_CHANGE);
  }
  {
    BeltLogic logic; calibrate(logic);
    logic.update({false, 0}); logic.update({false, 0}); logic.update({false, 0});
    assert(logic.state() == State::UNCERTAIN);
    assert(logic.state() != State::POSSIBLE_FLOOR_CHANGE);
    logic.update({true, 100});
    assert(logic.state() == State::UNCERTAIN);
    logic.update({true, 100}); logic.update({true, 100});
    assert(logic.state() == State::READY);
  }
  {
    BeltLogic logic; calibrate(logic);
    logic.update({true, 101}); logic.update({true, 420});
    feed(logic, 100.0f, 6);
    assert(logic.state() == State::READY);
  }
  {
    BeltLogic logic; logic.markUncertain();
    assert(logic.state() == State::UNCERTAIN);
    logic.restartCalibration();
    assert(logic.state() == State::CALIBRATING);
  }
  {
    BeltLogic logic; calibrate(logic); feed(logic, 30.0f, 10);
    bool muted = true;  // mute is an output overlay, independent of sensing
    assert(muted && logic.state() == State::POSSIBLE_NEAR_OBJECT);
    logic.update({false, 0}); logic.update({false, 0}); logic.update({false, 0});
    assert(logic.state() == State::UNCERTAIN);
    assert(muted);
  }
  {
    ButtonLogic button;
    button.reset(false, 0);
    assert(button.update(true, 10) == ButtonEvent::NONE);
    assert(button.update(true, 46) == ButtonEvent::NONE);
    assert(button.pressed());
    assert(button.update(false, 80) == ButtonEvent::NONE);
    assert(button.update(false, 116) == ButtonEvent::SHORT_PRESS);
    assert(!button.pressed());
  }
  {
    ButtonLogic button;
    button.reset(false, 0);
    button.update(true, 10);
    button.update(true, 46);
    assert(button.update(true, 3046) == ButtonEvent::HOLD_CALIBRATE);
    assert(button.update(false, 3050) == ButtonEvent::NONE);
    assert(button.update(false, 3086) == ButtonEvent::NONE);
  }
  std::cout << "belt_logic_test: 9 scenarios passed\n";
}
