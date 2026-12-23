#include "capture_device.h"

#include <charconv>

#include "backend.h"

namespace gamepilot {

namespace {

std::optional<int> parse_index(const std::string& device) {
  int index = 0;
  const char* end = device.data() + device.size();
  const auto [ptr, error] = std::from_chars(device.data(), end, index);
  if (error != std::errc() || ptr != end) {
    return std::nullopt;
  }
  return index;
}

// "avf:A (USB Video, index 0), avf:B (USB Video, index 1)", or "none".
std::string describe_present(const std::vector<CaptureDeviceInfo>& devices) {
  if (devices.empty()) {
    return "none";
  }
  std::string text;
  for (const CaptureDeviceInfo& device : devices) {
    if (!text.empty()) {
      text += ", ";
    }
    text += std::string(kAvfoundationIdPrefix) + device.id + " (" +
            device.name + ", index " + std::to_string(device.index) + ")";
  }
  return text;
}

}  // namespace

CaptureOpenTarget resolve_capture_device(
    const std::string& device,
    const std::function<std::vector<CaptureDeviceInfo>()>& list_devices) {
  if (const std::optional<int> index = parse_index(device)) {
    return {.index = index, .path = {}, .avfoundation = false};
  }
  if (!device.starts_with(kAvfoundationIdPrefix)) {
    return {.index = std::nullopt, .path = device, .avfoundation = false};
  }
  const std::string id = device.substr(kAvfoundationIdPrefix.size());
  if (id.empty()) {
    throw BackendError("capture device " + device + " has no id after " +
                       std::string(kAvfoundationIdPrefix));
  }
  const std::vector<CaptureDeviceInfo> devices = list_devices();
  for (const CaptureDeviceInfo& present : devices) {
    if (present.id == id) {
      return {.index = present.index, .path = {}, .avfoundation = true};
    }
  }
  // Never fall back to an index: the wrong card would drive one console
  // while watching another.
  throw BackendError("no capture device " + device +
                     "; present: " + describe_present(devices));
}

std::optional<std::string> stable_capture_name(
    const std::string& device,
    const std::function<std::vector<CaptureDeviceInfo>()>& list_devices) {
  if (device.starts_with(kAvfoundationIdPrefix) ||
      device.starts_with(kLinuxPortPathPrefix)) {
    return device;
  }
  const std::optional<int> index = parse_index(device);
  if (!index) {
    return std::nullopt;
  }
  try {
    for (const CaptureDeviceInfo& present : list_devices()) {
      if (present.index == *index) {
        return std::string(kAvfoundationIdPrefix) + present.id;
      }
    }
  } catch (const BackendError&) {
    // This platform cannot list them.
  }
  return std::nullopt;
}

bool reopen_capture_device(
    const std::string& stable_name,
    const std::function<std::vector<CaptureDeviceInfo>()>& list_devices,
    const std::function<bool(const CaptureOpenTarget&)>& open,
    const std::function<void()>& release) {
  release();
  try {
    const CaptureOpenTarget target =
        resolve_capture_device(stable_name, list_devices);
    if (!open(target)) {
      return false;
    }
    if (resolve_capture_device(stable_name, list_devices).index ==
        target.index) {
      return true;
    }
  } catch (const BackendError&) {
    // Not plugged in, before or after the open.
  }
  release();
  return false;
}

std::string format_capture_devices(
    const std::vector<CaptureDeviceInfo>& devices) {
  std::string text;
  for (const CaptureDeviceInfo& device : devices) {
    text += std::to_string(device.index) + "\t" +
            std::string(kAvfoundationIdPrefix) + device.id + "\t" +
            device.name + "\n";
  }
  return text;
}

}  // namespace gamepilot
