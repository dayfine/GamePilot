// Unit tests for resolving `--capture` (capture_device.h) against an injected
// device list: indices and paths pass through, an "avf:" id resolves to its
// OpenCV index, and an unknown id is an error naming the ids present.

#include "capture_device.h"

#include <algorithm>
#include <cstddef>
#include <string>
#include <vector>

#include "backend.h"
#include "check.h"

using namespace gamepilot;

namespace {

// The two MacroSilicon MS2109 cards of the 2026-12-18 setup, as AVFoundation
// names them, in OpenCV's order (sorted by uniqueID).
std::vector<CaptureDeviceInfo> two_identical_cards() {
  return {
      {.index = 0, .id = "0x110000534d2109", .name = "USB Video"},
      {.index = 1, .id = "0x1140000534d2109", .name = "USB Video"},
  };
}

// A lister that fails the test if called: an index or a path needs no list.
std::vector<CaptureDeviceInfo> must_not_list() {
  CHECK(false);
  return {};
}

// The message of the BackendError `device` resolves to, or "" if none.
std::string resolve_error(const std::string& device,
                          const std::vector<CaptureDeviceInfo>& devices) {
  try {
    resolve_capture_device(device, [&] { return devices; });
  } catch (const BackendError& error) {
    return error.what();
  }
  return "";
}

void check_index_passes_through() {
  const CaptureOpenTarget target = resolve_capture_device("1", must_not_list);
  CHECK(target.index == 1);
  CHECK(!target.avfoundation);
}

void check_path_passes_through() {
  const std::string path = "/dev/v4l/by-id/usb-MACROSILICON_USB_Video-video0";
  const CaptureOpenTarget target = resolve_capture_device(path, must_not_list);
  CHECK(!target.index.has_value());
  CHECK(target.path == path);
  CHECK(!resolve_capture_device("12a", must_not_list).index.has_value());
}

void check_avfoundation_id_resolves() {
  const auto list = [] { return two_identical_cards(); };
  const CaptureOpenTarget second =
      resolve_capture_device("avf:0x1140000534d2109", list);
  CHECK(second.index == 1);
  CHECK(second.avfoundation);
  CHECK(resolve_capture_device("avf:0x110000534d2109", list).index == 0);
}

void check_unknown_id_lists_present() {
  const std::string error =
      resolve_error("avf:0x120000534d2109", two_identical_cards());
  CHECK(error.find("no capture device avf:0x120000534d2109") !=
        std::string::npos);
  CHECK(error.find("avf:0x110000534d2109 (USB Video, index 0)") !=
        std::string::npos);
  CHECK(error.find("avf:0x1140000534d2109 (USB Video, index 1)") !=
        std::string::npos);
  CHECK(resolve_error("avf:0x1", {}).find("present: none") !=
        std::string::npos);
}

void check_empty_id_is_an_error() {
  CHECK(resolve_error("avf:", two_identical_cards()).find("no id") !=
        std::string::npos);
}

// The name a card is opened again by: never a bare index, which can be the
// other card once one of them is unplugged.
void check_stable_name() {
  const auto list = [] { return two_identical_cards(); };
  CHECK(stable_capture_name("1", list) == "avf:0x1140000534d2109");
  CHECK(!stable_capture_name("2", list));
  CHECK(!stable_capture_name("0", []() -> std::vector<CaptureDeviceInfo> {
    throw BackendError("cannot list");
  }));
  CHECK(stable_capture_name("avf:0x1", must_not_list) == "avf:0x1");
  const std::string port_path =
      "/dev/v4l/by-path/pci-0000:00:14.0-usb-0:2:1.0-video-index0";
  CHECK(stable_capture_name(port_path, must_not_list) == port_path);
  CHECK(!stable_capture_name("/dev/video0", must_not_list));
  CHECK(!stable_capture_name(
      "/dev/v4l/by-id/usb-MACROSILICON_USB_Video-video-index0", must_not_list));
}

// What a reopen of the second card did, with `lists` the cards present at each
// listing (the last one from then on).
struct Reopened {
  bool ok = false;
  std::string steps;  // "release", "open INDEX", in order
};

Reopened reopen_second_card(std::vector<std::vector<CaptureDeviceInfo>> lists,
                            bool opens = true) {
  Reopened result;
  std::size_t listing = 0;
  result.ok = reopen_capture_device(
      "avf:0x1140000534d2109",
      [&] { return lists[std::min(listing++, lists.size() - 1)]; },
      [&](const CaptureOpenTarget& target) {
        result.steps += "open " + std::to_string(target.index.value()) + ";";
        return opens;
      },
      [&] { result.steps += "release;"; });
  return result;
}

// Opened again only as the same card, though cards come and go meanwhile.
void check_reopen() {
  const std::vector<CaptureDeviceInfo> both = two_identical_cards();
  const std::vector<CaptureDeviceInfo> first_only = {both[0]};
  const std::vector<CaptureDeviceInfo> second_only = {
      {.index = 0, .id = both[1].id, .name = both[1].name}};
  const auto check = [](const Reopened& result, bool ok,
                        const std::string& steps) {
    CHECK(result.ok == ok);
    CHECK(result.steps == steps);
  };
  check(reopen_second_card({both}), true, "release;open 1;");
  check(reopen_second_card({second_only}), true, "release;open 0;");
  check(reopen_second_card({both}, false), false, "release;open 1;");
  check(reopen_second_card({first_only}), false, "release;release;");
  // The first card came back while index 0 was being opened: 0 is now that one.
  check(reopen_second_card({second_only, both}), false,
        "release;open 0;release;");
  // The second card left while it was being opened.
  check(reopen_second_card({both, first_only}), false,
        "release;open 1;release;");
}

void check_format() {
  CHECK(format_capture_devices(two_identical_cards()) ==
        "0\tavf:0x110000534d2109\tUSB Video\n"
        "1\tavf:0x1140000534d2109\tUSB Video\n");
  CHECK(format_capture_devices({}).empty());
}

}  // namespace

int main() {
  check_index_passes_through();
  check_path_passes_through();
  check_avfoundation_id_resolves();
  check_unknown_id_lists_present();
  check_empty_id_is_an_error();
  check_stable_name();
  check_reopen();
  check_format();
  return TEST_RESULT();
}
