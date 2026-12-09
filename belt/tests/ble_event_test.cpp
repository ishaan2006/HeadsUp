#include "../main_ble/DoublePressLogic.hpp"
#include <cassert>
#include <iostream>
using namespace headsup;
int main() {
  { DoublePressLogic l; assert(l.release(10)==PressEvent::NONE); assert(l.update(611)==PressEvent::SHORT_PRESS); }
  { DoublePressLogic l; l.release(10); assert(l.release(610)==PressEvent::FIND_OBJECT); assert(l.update(1200)==PressEvent::NONE); }
  { DoublePressLogic l; l.release(10); assert(l.release(300)==PressEvent::FIND_OBJECT); assert(l.release(500)==PressEvent::NONE); assert(l.update(1101)==PressEvent::SHORT_PRESS); }
  { DoublePressLogic l; l.release(10); assert(l.release(611)==PressEvent::NONE); assert(l.update(1212)==PressEvent::SHORT_PRESS); }
  { DoublePressLogic l; assert(l.hold()==PressEvent::HOLD_CALIBRATE); assert(l.update(4000)==PressEvent::NONE); }
  std::cout << "ble_event_test: 5 scenarios passed\n";
}
