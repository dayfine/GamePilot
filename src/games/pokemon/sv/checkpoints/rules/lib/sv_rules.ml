module Pose = Engine_rules.Zone_pose
module Walk_args = Walk_args
module Camera_focal = Camera_focal
module Camera_turn = Camera_turn
module Keyframe_gate = Keyframe_gate
module Keyframe_steer = Keyframe_steer
module Goal_route = Goal_route
module Fly_route = Fly_route
module Barrage_step = Barrage_step
module Move_type = Move_type
module Remember_move = Remember_move
module Mart_order = Mart_order
module Glide = Glide
module Transfer_zone = Transfer_zone
module Action = Action

module Postconditions = struct
  type t = unit
  type reads = unit

  let check () () = []
  let to_lines () = []
end

(* The camera turns in whole game frames, each moving a far scene 68-75 px: a
   30 ms tap turns 0 or 1 frame, 50 ms 1 or 2, 80 ms 2, 120 ms 3, 200 ms 6. *)
let camera_tap_rate : Camera_aim.tap_rate =
  {
    ms_per_hundred_px = 45;
    min_tap_ms = 40;
    max_tap_ms = 250;
    min_tap_px = 70;
    right_moves_scene_left = true;
  }

type camera_yaw = { standing : float; running : float; dead_ms : float }

(* Full circles (Camera_turn): 0.088 deg/ms. The far-band reads of 0.079
   running and 0.085 standing took the focal length as 1400 px. *)
let camera_yaw =
  {
    standing = Camera_turn.deg_per_ms;
    running = Camera_turn.deg_per_ms;
    dead_ms = 0.;
  }

let item_beam_landmark = "item_beam"
let landmark_readers = [ item_beam_landmark ]
let ends_at _ = None
let position () = None
let end_place () = None

(* No action here is known not to make a promise of a change: each is
   checked unless every event was skipped. *)
let can_change (_ : Action.t Engine_rules.Event_action.t)
    (_ : Engine_postcondition.Postcondition.result) =
  true
