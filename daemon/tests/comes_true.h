// Waiting in a test for something that must happen, however slow the machine.

#pragma once

#include <chrono>
#include <thread>

namespace gamepilot::test {

// How long a test waits for something that must happen. Only a fault takes
// this long, so a slow machine does not fail the test.
inline constexpr std::chrono::seconds kPatience{20};

// Waits until `holds()`; false when it does not within kPatience.
template <typename Holds>
bool comes_true(Holds holds) {
  const auto deadline = std::chrono::steady_clock::now() + kPatience;
  while (!holds()) {
    if (std::chrono::steady_clock::now() >= deadline) {
      return false;
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(1));
  }
  return true;
}

}  // namespace gamepilot::test
