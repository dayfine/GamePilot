(* The search's walks by Route 7's east gate on pokefirered's layouts (Route7,
   Route7_EastEntrance, CeladonCity): the gate's west door is an arrow warp at
   Route 7's (15, 10), pressed east, letting out onto the same tile; grass from
   (15, 6) up; inside, the warp back is (1, 5), pressed west, clear of the
   guard's triggers at x = 6. From Celadon's Fly spot (48, 12) east into Route
   7's (0, 2), down column 6 (past row 8's ledges) and along row 9. Tap_walk's
   taps, one tile each. Not in the fork. *)

open Frlg_readers
module M = Menu_input

type leg = { button : Wire.button; tiles : int }

let up_to_grass = [ { button = Up; tiles = 4 } ]
let down_to_gate = [ { button = Down; tiles = 4 } ]

let from_fly_spot =
  [
    { button = Right; tiles = 18 };
    { button = Down; tiles = 7 };
    { button = Right; tiles = 9 };
    { button = Down; tiles = 1 };
  ]

let leg_steps legs = List.fold_left (fun n leg -> n + leg.tiles) 0 legs

(* The two arrow warps, counted as Repel steps to stay high. *)
let warp_steps = 2
let round_steps = leg_steps up_to_grass + leg_steps down_to_gate + warp_steps
let fly_steps = leg_steps from_fly_spot

(* Tap_walk's timings. *)
let turn_ms = 25
let turn_settle_ms = 150
let tile_hold_ms = 100
let tile_pause_ms = 260

let leg_presses leg =
  M.hold ~hold_ms:turn_ms ~cooldown_ms:turn_settle_ms leg.button
  :: List.init leg.tiles (fun _ ->
         M.hold ~hold_ms:tile_hold_ms ~cooldown_ms:tile_pause_ms leg.button)

(* A walk through grass stops at a battle's first flash, so its intro
   is still timed by the shiny check. *)
let encountered = ref false

let walk legs =
  if
    Roamer_travel.stopped
      (List.concat_map leg_presses legs)
      ~stop:Spin_for_encounter.encounter
  then encountered := true

let faded m = (Screen_facts.of_measurements m).fade <> No_fade
let warp_hold_ms = 3000
let fade_wait_ms = 5000
let settle_ms = 500

(* Holds [button] until the screen fades into a warp, then waits it out. *)
let warped button =
  Roamer_travel.stopped
    [ M.hold ~hold_ms:warp_hold_ms ~cooldown_ms:0 button ]
    ~stop:faded
  &&
  match Effects.await ~timeout_ms:fade_wait_ms (fun m -> not (faded m)) with
  | Holds _ ->
      ignore (Effects.submit [ Wire.Wait { wait_ms = settle_ms } ]);
      true
  | Timeout -> false

let enter_gate () = warped Wire.Right
let leave_gate () = warped Wire.Left

(* Inside, off the warp tile and back onto it: (2, 5) and (1, 5). *)
let inside_step i =
  walk [ { button = (if i mod 2 = 0 then Right else Left); tiles = 1 } ]

let walk_up () = walk up_to_grass
let walk_down () = walk down_to_gate
let walk_from_fly_spot () = walk from_fly_spot
