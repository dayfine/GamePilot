(* The search's walks between the rival's house in Pallet Town and Route 1's
   grass, tile by tile on pokefirered's layouts (data/maps/PalletTown,
   PalletTown_RivalsHouse): the house door at (15, 7), the gap to Route 1 in
   column 12 (the sign at (13, 7) blocks column 13), Route 1's grass from its
   row 39 up, and Pallet Town's Fly spot at (6, 8) (HEAL_LOCATION_PALLET_TOWN).
   Tap_walk's taps (a turn, then 100 ms per tile), so each tap is one tile.
   Not in the fork. *)

open Frlg_readers
module M = Menu_input

type leg = { button : Wire.button; tiles : int }

(* The door steps the player out onto (15, 8): three left to column 12, nine
   up to Route 1's first grass tile (12, 39). *)
let out_to_grass = [ { button = Left; tiles = 3 }; { button = Up; tiles = 9 } ]

(* Ten down to (12, 9), three right to (15, 9); the door is two up. *)
let back_to_door =
  [ { button = Down; tiles = 10 }; { button = Right; tiles = 3 } ]

let from_fly_spot = [ { button = Right; tiles = 9 } ]
let leg_steps legs = List.fold_left (fun n leg -> n + leg.tiles) 0 legs

(* The step out of the door and the two into it, counted as Repel steps. *)
let door_steps = 3
let round_steps = leg_steps out_to_grass + leg_steps back_to_door + door_steps
let fly_steps = leg_steps from_fly_spot + door_steps

(* Tap_walk's timings. *)
let turn_ms = 25
let turn_settle_ms = 150
let tile_hold_ms = 100
let tile_pause_ms = 260

let leg_presses leg =
  M.hold ~hold_ms:turn_ms ~cooldown_ms:turn_settle_ms leg.button
  :: List.init leg.tiles (fun _ ->
         M.hold ~hold_ms:tile_hold_ms ~cooldown_ms:tile_pause_ms leg.button)

let walk legs = ignore (Effects.submit (List.concat_map leg_presses legs))
let faded m = (Screen_facts.of_measurements m).fade <> No_fade
let door_hold_ms = 4000
let fade_wait_ms = 5000

(* After the door steps out the player (Gen 3's door exit: the door opens and
   the player steps down a tile). *)
let exit_settle_ms = 1500
let entry_settle_ms = 300

(* Holds [button] until the screen fades into a warp, then waits it out. *)
let warped button ~settle_ms =
  Roamer_travel.stopped
    [ M.hold ~hold_ms:door_hold_ms ~cooldown_ms:0 button ]
    ~stop:faded
  &&
  match Effects.await ~timeout_ms:fade_wait_ms (fun m -> not (faded m)) with
  | Holds _ ->
      ignore (Effects.submit [ Wire.Wait { wait_ms = settle_ms } ]);
      true
  | Timeout -> false

(* Up from (15, 8) or (15, 9) into the door. *)
let enter () = warped Wire.Up ~settle_ms:entry_settle_ms

(* Down onto (or on) the mat inside: out onto (15, 8). *)
let leave () = warped Wire.Down ~settle_ms:exit_settle_ms

(* One step inside the house, up off the mat and back down onto it. *)
let inside_step i =
  walk [ { button = (if i mod 2 = 0 then Up else Down); tiles = 1 } ]

let walk_out () = walk out_to_grass
let walk_back () = walk back_to_door
let walk_from_fly_spot () = walk from_fly_spot
