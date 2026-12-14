(* The live presses of the Day Care step route: holds to walls raced against a
   box, taps, the door's fades, SELECT for the bike. *)

open Daycare_step_route
module M = Menu_input
module Mech = Grid_maps.Move_mechanics

(* Timings in ms. On the bike a tile is MOVE_SPEED_FAST_2 (6 frames, bike.c's
   PlayerRideWaterCurrent), counted as 7 for the frame between. *)
let leg_release_ms = 300
let bike_tile_ms = 117
let bike_overshoot_ms = 250
let walk_tile_ms = Mech.frlg.walk.tile.across_ms

(* On foot a wall leg is held this long past its last tile: the user's limit on
   time spent bumping the wall. *)
let foot_overshoot_ms = 250

(* A turn tap sent while a wall leg's last bump still runs walked a tile on
   the console (1000 ms was measured after a two-tile overshoot): a tapped leg
   waits this long first. *)
let tap_settle_ms = 700
let box_clear_ms = 1500

(* A new direction held turns first; the hold's start covers that turn. *)
let foot_wall_hold leg =
  M.hold
    ~hold_ms:
      (Mech.frlg.turn_tap_ms + (walk_tile_ms * leg.tiles) + foot_overshoot_ms)
    ~cooldown_ms:0 (M.dpad leg.direction)

let bike_wall_hold leg =
  M.hold
    ~hold_ms:((bike_tile_ms * leg.tiles) + bike_overshoot_ms)
    ~cooldown_ms:leg_release_ms (M.dpad leg.direction)

let foot_tap direction =
  let tap = Mech.frlg.walk.tap in
  M.hold ~hold_ms:tap.hold_ms ~cooldown_ms:tap.release_ms (M.dpad direction)

let taps leg = List.init leg.tiles (fun _ -> foot_tap leg.direction)

(* A leg not to a wall: the bump waited out, a turn, then a tap a tile. *)
let tapped_leg leg =
  Wire.Wait { wait_ms = tap_settle_ms }
  :: Frlg_overworld.Route_legs.turn_tap leg.direction
  @ taps leg

let submit commands = ignore (Effects.submit commands : Wire.batch_done)

(* Off a mat: the door's fade must start within [door.hold_ms] and
   [door.fade_late_ms] after; then the fade-in and the door's step out, as
   {!Egg_presses.leave_day_care}. *)
type door_waits = { hold_ms : int; fade_late_ms : int; settle_ms : int }

let door = { hold_ms = 1000; fade_late_ms = 500; settle_ms = 3000 }

let fade_seen button () =
  match
    Effects.race
      [ M.hold ~hold_ms:door.hold_ms ~cooldown_ms:0 button ]
      ~stop:Frlg_overworld.Warp_wait.faded
  with
  | Effects.Stopped _ -> true
  | Finished _ -> (
      match
        Effects.await ~timeout_ms:door.fade_late_ms
          Frlg_overworld.Warp_wait.faded
      with
      | Holds _ -> true
      | Timeout -> false)

let through_door button () =
  let faded =
    Effects.with_probes Frlg_readers.Screen_facts.probes (fade_seen button)
  in
  if faded then
    ignore (Effects.await ~timeout_ms:door.settle_ms (fun _ -> false));
  faded

type select_waits = { hold_ms : int; mount_ms : int; box_ms : int }

(* A box after SELECT (OAK's "This isn't the time to use that!") means
   another item is registered: the legs would be walked, at the bike's
   timings. *)
let select = { hold_ms = 200; mount_ms = 1000; box_ms = 500 }

let select_mounts () =
  submit
    [ M.hold ~hold_ms:select.hold_ms ~cooldown_ms:select.mount_ms Wire.Select ];
  Effects.await ~timeout_ms:select.box_ms Frlg_readers.Dialog.dialog_up
  = Effects.Timeout

let mount_bike () = Effects.with_probes Frlg_readers.Dialog.probes select_mounts
let ride_hold leg = [ bike_wall_hold leg ]

(* Back to back with the next leg: a lap's legs reverse at a wall, where the
   bike already stands still, so the next direction is pressed at once. *)
let ride_hold_back_to_back leg =
  [
    M.hold
      ~hold_ms:((bike_tile_ms * leg.tiles) + bike_overshoot_ms)
      ~cooldown_ms:0 (M.dpad leg.direction);
  ]

(* A box left up after a hold (a sign read on a bump into its wall, as the
   Pokemon Center's on an earlier loop) is cleared, or the next leg's hold
   would not move the player. On foot this wait also lets the last bump end. *)
let box_check_ms = 300

let clear_late_box () =
  match
    Effects.await ~timeout_ms:box_check_ms Frlg_readers.Dialog.dialog_up
  with
  | Holds _ -> M.mash Wire.B box_clear_ms
  | Timeout -> ()

(* The leg raced against a box: once one shows, B clears it and the leg is held
   to its wall again. *)
let race_to_wall ~tile_ms hold leg =
  let start = Effects.now () in
  match Effects.race hold ~stop:Frlg_readers.Dialog.dialog_up with
  | Effects.Finished _ ->
      clear_late_box ();
      None
  | Stopped _ ->
      let elapsed = Effects.now () -. start in
      let tiles_in = int_of_float elapsed / tile_ms in
      M.mash Wire.B box_clear_ms;
      submit hold;
      clear_late_box ();
      Some (min leg.tiles tiles_in)

let raced ~tile_ms hold leg =
  Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
      race_to_wall ~tile_ms hold leg)

let ride leg = raced ~tile_ms:bike_tile_ms (ride_hold leg) leg

let walk leg =
  if leg.to_wall then raced ~tile_ms:walk_tile_ms [ foot_wall_hold leg ] leg
  else (
    submit (tapped_leg leg);
    None)

let live_game_steps ~log =
  {
    walk;
    tap_ahead = (fun leg -> submit (taps leg));
    leave_house = through_door Wire.Down;
    reenter_house = through_door Wire.Up;
    mount_bike;
    ride;
    log;
  }
