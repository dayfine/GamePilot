// list_capture_devices on platforms without AVFoundation (capture_device.h).
// On Linux a stable name is already a path (/dev/v4l/by-path/..., the USB
// port), which --capture opens as is.

#include "backend.h"
#include "capture_device.h"

namespace gamepilot {

std::vector<CaptureDeviceInfo> list_capture_devices() {
  throw BackendError(
      "listing capture devices needs macOS (AVFoundation); on Linux use a "
      "/dev/v4l/by-path/... path as --capture");
}

}  // namespace gamepilot
