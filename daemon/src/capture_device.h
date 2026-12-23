// Which capture card `--capture DEVICE` names, and how OpenCV is to open it.
//
// DEVICE is one of:
//   - an OpenCV index ("0"): opened as is. Two identical cards (e.g. two
//     MacroSilicon MS2109 "USB Video" with no serial numbers) can swap
//     indices after a re-plug, so an index is not a stable name;
//   - "avf:<uniqueID>" (macOS): the card's AVFoundation uniqueID, e.g.
//     "avf:0x110000534d2109". For a USB card that is its USB location (the
//     port it is plugged into) followed by its vendor and product ids, so it
//     names the same card as long as it stays in the same port. It is
//     resolved to the index OpenCV's AVFoundation backend gives that card
//     (capture_device_list_mac.mm), and an id not present is an error listing
//     the ids that are;
//   - anything else (a path such as /dev/v4l/by-id/... on Linux, or a name):
//     passed to OpenCV as is.
//
// `gamepilot_daemon --list-captures` prints each card's index, id and name
// (format_capture_devices). Listing opens no device.

#pragma once

#include <functional>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace gamepilot {

// One video capture device, in the order OpenCV numbers them.
struct CaptureDeviceInfo {
  int index = 0;     // OpenCV's index for it
  std::string id;    // AVFoundation uniqueID (no prefix)
  std::string name;  // localized name, e.g. "USB Video"
};

// The prefix of a `--capture` value that names a card by its AVFoundation
// uniqueID.
inline constexpr std::string_view kAvfoundationIdPrefix = "avf:";

// The folder where Linux names a card by the USB port it is plugged into.
inline constexpr std::string_view kLinuxPortPathPrefix = "/dev/v4l/by-path/";

// What to pass cv::VideoCapture::open: an index, or else a path or name.
struct CaptureOpenTarget {
  std::optional<int> index;
  std::string path;  // when there is no index
  // The index is AVFoundation's (an "avf:" id): open it with that backend,
  // whose numbering it was resolved against.
  bool avfoundation = false;
};

// Lists the video capture devices without opening any, in OpenCV's order.
// Throws BackendError on a platform that cannot list them (all but macOS).
std::vector<CaptureDeviceInfo> list_capture_devices();

// Resolves a `--capture` value. `list_devices` is called only for an
// "avf:" id. Throws BackendError when the id is empty or not present (the
// message lists the ids that are).
CaptureOpenTarget resolve_capture_device(
    const std::string& device,
    const std::function<std::vector<CaptureDeviceInfo>()>& list_devices);

// A `--capture` value that still names the same card after a re-plug, for
// opening it again: an index becomes the "avf:" id of the card it is now, and
// an "avf:" id or a /dev/v4l/by-path path, both tied to the USB port, stays as
// it is. Nothing for the rest, which could by then be another console's card:
// an index where the cards cannot be listed, /dev/videoN (numbered in the
// order cards appear) and /dev/v4l/by-id (two cards with no serial number
// share one name).
std::optional<std::string> stable_capture_name(
    const std::string& device,
    const std::function<std::vector<CaptureDeviceInfo>()>& list_devices);

// Opens a card again by its stable name, and only that card: `release` closes
// the old session first, then the name is resolved and passed to `open`, and
// resolved once more. A card that appeared or left in between moves the
// indices, so when the name no longer gives the index that was opened, what
// opened may be another console's card: it is released. False when the card is
// not present, did not open, or was released.
bool reopen_capture_device(
    const std::string& stable_name,
    const std::function<std::vector<CaptureDeviceInfo>()>& list_devices,
    const std::function<bool(const CaptureOpenTarget&)>& open,
    const std::function<void()>& release);

// One line per device, "INDEX\tavf:ID\tNAME\n": the second column is the
// `--capture` value that names that card.
std::string format_capture_devices(
    const std::vector<CaptureDeviceInfo>& devices);

}  // namespace gamepilot
