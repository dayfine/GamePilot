// Lists the video capture devices as OpenCV's AVFoundation backend numbers
// them, one line each: index, unique id, name. Same list and order as
// `gamepilot_daemon --list-captures` (daemon/src/capture_device_list_mac.mm,
// after OpenCV's cap_avfoundation_mac.mm): the video and muxed devices, sorted
// by unique id. The daemon's --capture takes the index or, stable across
// launches, "avf:" followed by the id. Lists only: opens no device, so it is
// safe while another program uses a card.
//
//   swift daemon/tools/list_capture_devices.swift
import AVFoundation

let devices = (AVCaptureDevice.devices(for: .video)
  + AVCaptureDevice.devices(for: .muxed))
  .sorted { ($0.uniqueID as NSString).compare($1.uniqueID) == .orderedAscending }
for (index, device) in devices.enumerated() {
  print("\(index)\t\(device.uniqueID)\t\(device.localizedName)")
}
