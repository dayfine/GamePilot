// Runs slow probe reads on a thread of their own, one after the other: the
// server's thread also hands timed inputs to the controller, and a read that
// takes tens of milliseconds would hold them up.

#pragma once

#include <condition_variable>
#include <deque>
#include <functional>
#include <future>
#include <memory>
#include <mutex>
#include <thread>
#include <type_traits>
#include <utility>

namespace gamepilot {

class ReadThread {
 public:
  ReadThread() = default;
  // Ends the read under way and drops the rest.
  ~ReadThread();
  ReadThread(const ReadThread&) = delete;
  ReadThread& operator=(const ReadThread&) = delete;

  // Queues `read`, a function without arguments; what it returns or throws
  // comes through the future. It runs while the caller goes on, so it must own
  // what it uses.
  template <class Read>
  std::future<std::invoke_result_t<Read>> run(Read read) {
    auto task =
        std::make_shared<std::packaged_task<std::invoke_result_t<Read>()>>(
            std::move(read));
    auto result = task->get_future();
    add([task] { (*task)(); });
    return result;
  }

 private:
  void add(std::function<void()> job);
  void work();

  std::mutex mutex_;
  std::condition_variable changed_;
  std::deque<std::function<void()>> jobs_;
  bool stopping_ = false;
  std::thread thread_;  // started by the first read
};

}  // namespace gamepilot
