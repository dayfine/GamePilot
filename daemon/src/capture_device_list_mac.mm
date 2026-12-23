// list_capture_devices on macOS (capture_device.h): the AVFoundation video
// devices numbered exactly as OpenCV's AVFoundation backend numbers them, so
// an "avf:" id resolves to the index OpenCV opens.
//
// OpenCV 5.0.0 (the Homebrew opencv this daemon builds against;
// modules/videoio/src/cap_avfoundation_mac.mm, CvCaptureCAM::
// startCaptureDevice) takes [AVCaptureDevice devicesWithMediaType:
// AVMediaTypeVideo] followed by devicesWithMediaType:AVMediaTypeMuxed, then
// sorts that array by uniqueID with -[NSString compare:]; the index is the
// position in the sorted array. OpenCV 4.x does the same. Not a
// DiscoverySession, whose order (and device types) differ, and not ffmpeg's
// avfoundation order: either can disagree with OpenCV's index. If a newer
// OpenCV changes its list, this file must follow it (OpenCV's 5.x branch has
// cv::enumerate_AVFoundation_devices, which would replace it).
//
// Only lists: opens no device, so it is safe while another program captures.

#include <string>
#include <vector>

#include "capture_device.h"

#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>

namespace gamepilot {

namespace {

std::string utf8(NSString* text) {
  const char* bytes = text.UTF8String;
  return bytes == nullptr ? std::string() : std::string(bytes);
}

// OpenCV's device array, in its order (see the file comment).
NSArray<AVCaptureDevice*>* opencv_ordered_devices() {
  // devicesWithMediaType: is deprecated since macOS 10.15, but it is what
  // OpenCV calls; a replacement could list or order the devices differently.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  NSArray<AVCaptureDevice*>* devices =
      [[AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo]
          arrayByAddingObjectsFromArray:[AVCaptureDevice
                                            devicesWithMediaType:
                                                AVMediaTypeMuxed]];
#pragma clang diagnostic pop
  return [devices sortedArrayUsingComparator:^NSComparisonResult(
                      AVCaptureDevice* d1, AVCaptureDevice* d2) {
    return [d1.uniqueID compare:d2.uniqueID];
  }];
}

}  // namespace

std::vector<CaptureDeviceInfo> list_capture_devices() {
  std::vector<CaptureDeviceInfo> devices;
  @autoreleasepool {
    NSArray<AVCaptureDevice*>* ordered = opencv_ordered_devices();
    for (NSUInteger i = 0; i < ordered.count; i++) {
      AVCaptureDevice* device = ordered[i];
      devices.push_back({.index = static_cast<int>(i),
                         .id = utf8(device.uniqueID),
                         .name = utf8(device.localizedName)});
    }
  }
  return devices;
}

}  // namespace gamepilot
