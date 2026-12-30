(* The protocol's public face: the codec lives in one module per message
   family, re-exported here in the order the types were first defined. *)

type json = Yojson.Safe.t

type button = Command.button =
  | A
  | B
  | Select
  | Start
  | Right
  | Left
  | Up
  | Down
  | R
  | L
  | Home
  | X
  | Y
  | ZL
  | ZR
  | Plus
  | Minus
  | LStick
  | RStick

let all_buttons = Command.all_buttons
let string_of_button = Command.string_of_button
let button_of_string = Command.button_of_string
let switch_only = Command.switch_only

type stick = Command.stick

let stick = Command.stick

type command = Command.command =
  | Press of {
      buttons : button list;
      left_stick : stick option;
      right_stick : stick option;
      hold_ms : int;
      cooldown_ms : int;
    }
  | Wait of { wait_ms : int }

let press = Command.press

type box = Probe.box = { x : float; y : float; w : float; h : float }
type delivery = Probe.delivery = Every | Latest

type color_range = Probe.color_range = {
  min : int * int * int;
  max : int * int * int;
}

type probe_spec = Probe.probe_spec = {
  id : string;
  kind : string;
  box : box;
  delivery : delivery;
  template : string option;
  ink : color_range option;
  skip_seams : bool;
  color_range : color_range option;
  test : Line_shares.test;
  find : Blob_find.params option;
  motion_flow : Motion_flow.params option;
  keyframe : Keyframe_match.params option;
  camera_place : Camera_place.params option;
  upright_quads : Upright_quads.params option;
  ocr : Ocr.params option;
  pixel_shifts : Pixel_shifts.params option;
  scale : float option;
}

module Line_shares = Line_shares
module Blob_find = Blob_find
module Motion_flow = Motion_flow
module Keyframe_match = Keyframe_match
module Camera_place = Camera_place
module Upright_quads = Upright_quads
module Ocr = Ocr
module Pixel_shifts = Pixel_shifts
module Base64 = Base64

let color_stats_probe = Probe.color_stats_probe
let template_match_probe = Probe.template_match_probe
let template_ncc_probe = Probe.template_ncc_probe
let color_count_probe = Probe.color_count_probe
let line_shares_probe = Probe.line_shares_probe
let find_probe = Probe.find_probe
let gray_pixels_probe = Probe.gray_pixels_probe
let scaled_gray_pixels_probe = Probe.scaled_gray_pixels_probe
let motion_flow_probe = Probe.motion_flow_probe
let keyframe_match_probe = Probe.keyframe_match_probe
let camera_place_probe = Probe.camera_place_probe
let upright_quads_probe = Probe.upright_quads_probe
let ocr_probe = Probe.ocr_probe
let pixel_shifts_probe = Probe.pixel_shifts_probe

type rgb = Probe_result.rgb = { r : float; g : float; b : float }

type probe_result = Probe_result.probe_result =
  | Color_stats of { mean : rgb; stddev : rgb }
  | Template_match of { score : float; x : float; y : float }
  | Template_ncc of { score : float; x : float; y : float }
  | Color_count of { fraction : float; mean : rgb option }
  | Line_shares of Line_shares.t
  | Find of { blobs : Blob_find.blob list }
  | Gray_pixels of { width : int; height : int; pixels : string }
  | Motion_flow of Motion_flow.t
  | Keyframe_match of Keyframe_match.t
  | Camera_place of Camera_place.t
  | Upright_quads of Upright_quads.t
  | Ocr of Ocr.t
  | Pixel_shifts of Pixel_shifts.t
  | Other of json

type frame = Probe_result.frame = {
  seq : int;
  t_ms : float;
  probes : (string * probe_result) list;
}

type batch_done = Command.batch_done = {
  batch_id : string;
  seq : int;
  t_ms : float;
}

type backend = Backend.backend = {
  kind : string;
  game_code : string;
  frame_rate : float;
  width : int;
  height : int;
  viewport : Probe.box;
  game_width : int;
  game_height : int;
}

type hello_result = Backend.hello_result = {
  protocol : int;
  daemon : string;
  backend : backend;
  probe_kinds : string list;
  watch_notes : string list;
}

type submit_result = Command.submit_result = {
  batch_id : string;
  start_seq : int;
}

type error = Jsonrpc.error = {
  code : int;
  message : string;
  data : json option;
}

type call = Jsonrpc_call.call =
  | Hello of { protocol : int; client : string; run : Hello_run.t option }
  | Load_state of { path : string }
  | Reset
  | Save_state of { path : string }
  | Save_frame of { path : string }
  | Upload_template of { png : string }
  | Upload_point_map of { points : string; descriptors : string }
  | Subscribe of probe_spec list
  | Unsubscribe of string list
  | Submit of {
      batch_id : string;
      start_at_t_ms : float option;
      commands : command list;
    }
  | Cancel
  | Cancel_then of { batch_id : string; commands : command list }
  | Status
  | Lease_acquire of { owner : string; ttl_ms : int option; take_over : bool }
  | Lease_release
  | Shutdown
  | Keepawake_set of { seconds : int; key : string }
  | Viewport_set of { viewport : string }

type request = Jsonrpc.request = { id : int; call : call }
type response = Jsonrpc.response = { id : int; outcome : (json, error) result }

type gap = Jsonrpc_notification.gap = {
  from_seq : int;
  to_seq : int;
  from_t_ms : float;
  to_t_ms : float;
}

type notification = Jsonrpc_notification.notification =
  | Frame of { load : int; frame : frame }
  | Gap of gap
  | Batch_done of batch_done
  | Watch_plan of Watch.plan
  | Watch_log of string
  | Watch_run of Watch_run.t
  | Watch_counters of Watch.counter list
  | Watch_boxes of Watch.boxes
  | Stop of string
  | Keepawake of { key : string; idle_ms : int }

type message = Jsonrpc.message =
  | Request of request
  | Response of response
  | Notification of notification

let method_name = Jsonrpc_call.method_name
let message_of_json = Jsonrpc.message_of_json
let json_of_message = Jsonrpc.json_of_message
let message_of_string = Jsonrpc.message_of_string
let string_of_message = Jsonrpc.string_of_message
let hello_result_of_json = Backend.hello_result_of_json
let json_of_hello_result = Backend.json_of_hello_result

type load_state_result = Backend.load_state_result = { seq : int; load : int }

let load_state_result_of_json = Backend.load_state_result_of_json
let json_of_load_state_result = Backend.json_of_load_state_result
let save_result_of_json = Backend.save_result_of_json
let json_of_save_result = Backend.json_of_save_result

let upload_template_result_of_json =
  Probe_call_results.upload_template_result_of_json

let json_of_upload_template_result =
  Probe_call_results.json_of_upload_template_result

let upload_point_map_result_of_json =
  Probe_call_results.upload_point_map_result_of_json

let json_of_upload_point_map_result =
  Probe_call_results.json_of_upload_point_map_result

let subscribe_result_of_json = Probe_call_results.subscribe_result_of_json
let json_of_subscribe_result = Probe_call_results.json_of_subscribe_result
let unsubscribe_result_of_json = Probe_call_results.unsubscribe_result_of_json
let json_of_unsubscribe_result = Probe_call_results.json_of_unsubscribe_result
let submit_result_of_json = Command.submit_result_of_json
let json_of_submit_result = Command.json_of_submit_result
let cancel_result_of_json = Command.cancel_result_of_json
let json_of_cancel_result = Command.json_of_cancel_result

module Watch = Watch
module Watch_run = Watch_run
module Watch_registry = Watch_registry
module Daemon_status = Daemon_status
module Lease = Lease
module Shutdown = Shutdown
module Keepawake = Keepawake
module Hello_run = Hello_run
module Viewport_setting = Viewport_setting

type direction = Wire_log.direction = In | Out | Daemon

type log_line = Wire_log.log_line = {
  dir : direction;
  t_ms : float;
  conn : int option;
  owner : string option;
  msg : message;
}

let log_line_of_json = Wire_log.log_line_of_json
let json_of_log_line = Wire_log.json_of_log_line

type image_probes = Probe_images.image_probes

let image_probes_of_json = Probe_images.image_probes_of_json
let image_probes_of_string = Probe_images.image_probes_of_string
let read_image_probes = Probe_images.read_image_probes
