// ReadThread: reads off the caller's thread, in their order, and what a thread
// that goes leaves behind.

#include "read_thread.h"

#include <atomic>
#include <chrono>
#include <future>
#include <memory>
#include <string>
#include <thread>
#include <vector>

#include "check.h"

using namespace gamepilot;

namespace {

constexpr std::chrono::seconds kAtOnce(0);
constexpr std::chrono::seconds kPatience(60);

void check_reads_in_order() {
  ReadThread thread;
  std::promise<void> go;
  const std::shared_future<void> gone = go.get_future().share();
  std::vector<int> order;  // written on the thread, read once both are done
  std::future<std::thread::id> first = thread.run([&order, gone] {
    gone.wait();
    order.push_back(1);
    return std::this_thread::get_id();
  });
  std::future<std::string> second = thread.run([&order] {
    order.push_back(2);
    return std::string("second");
  });
  // The caller goes on while the first read is held up, and so is the second.
  CHECK(first.wait_for(kAtOnce) == std::future_status::timeout);
  CHECK(second.wait_for(kAtOnce) == std::future_status::timeout);
  go.set_value();
  CHECK(second.wait_for(kPatience) == std::future_status::ready);
  CHECK(second.get() == "second");
  CHECK(first.get() != std::this_thread::get_id());
  CHECK((order == std::vector<int>{1, 2}));
}

// It ends the read under way, and no one waits for the one queued behind it.
void check_goes_mid_read() {
  auto thread = std::make_unique<ReadThread>();
  std::promise<void> begun;
  std::atomic<bool> second_ran = false;
  const std::future<int> under_way = thread->run([&begun] {
    begun.set_value();
    constexpr std::chrono::milliseconds kRead(100);
    std::this_thread::sleep_for(kRead);
    return 1;
  });
  const std::future<int> queued = thread->run([&second_ran] {
    second_ran = true;
    return 2;
  });
  begun.get_future().wait();
  thread.reset();
  CHECK(under_way.wait_for(kAtOnce) == std::future_status::ready);
  CHECK(queued.wait_for(kAtOnce) == std::future_status::ready);
  CHECK(!second_ran);
}

}  // namespace

int main() {
  check_reads_in_order();
  check_goes_mid_read();
  ReadThread never_used;
  return TEST_RESULT();
}
