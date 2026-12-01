open Frlg_readers
module D = Grid_geometry.Direction
module M = Menu_input

(* A straight piece of a room's walk, as the fork's RoomLeg: [tiles]
   steps, a step tap a tile; none: a turn to face [direction]. [warp]: how the
   leg's last step's warp shows. *)
type warp = No_warp | Fade | Dim
type leg = { direction : D.t; tiles : int; warp : warp }

let leg ?(warp = No_warp) direction tiles = { direction; tiles; warp }

(* The fork's WARP_TIMEOUT: a warp's fade, or a dim warp's scene, shows. *)
let warp_timeout_ms = 8000
let fade_up_timeout_ms = 5000

(* From a black fade's end until the room is in full light (WARP_FADE_IN). *)
let warp_fade_in_ms = 300

(* Between looks at a dim warp's scene (DIM_WARP_POLL). *)
let dim_poll_ms = 150
let dim_warp_change = 30.0
let tap = Grid_maps.Move_mechanics.frlg.walk.tap

let step_tap direction =
  M.hold ~hold_ms:tap.hold_ms ~cooldown_ms:tap.release_ms (M.dpad direction)

let faded m = (Screen_facts.of_measurements m).fade <> Screen_state.Fade.No_fade

let middle m =
  Option.map
    (fun (s : Solid_color.stats) -> s.mean)
    (Solid_color.read m Screen_facts.fade_id)

let moved (a : Wire.rgb) (b : Wire.rgb) =
  Float.abs (a.r -. b.r) +. Float.abs (a.g -. b.g) +. Float.abs (a.b -. b.b)

(* The last step onto a black-fade warp: the fade is watched from the tap on,
   since it can be over before a wait started after it looks. *)
let step_into_fade direction =
  (match Effects.race [ step_tap direction ] ~stop:faded with
  | Stopped _ -> ()
  | Finished _ ->
      ignore
        (M.await_screen ~timeout_ms:warp_timeout_ms ~code:"no_warp_fade"
           "the lift door's fade" faded));
  ignore
    (M.await_screen ~timeout_ms:fade_up_timeout_ms ~code:"fade_stuck"
       "the room after the fade" (fun m -> not (faded m)));
  ignore (Effects.submit [ Wire.Wait { wait_ms = warp_fade_in_ms } ])

(* One look at a dim warp's scene: whether the middle of the screen has left
   [before] and held still since [last], the look before if it had left too. *)
let dim_reading before last now =
  let left = moved before now >= dim_warp_change in
  let still =
    Option.fold ~none:false
      ~some:(fun l -> moved l now < Scene_readings.max_still_change)
      !last
  in
  last := if left then Some now else None;
  left && still

(* A dim warp's end (the fork's wait_out_dim_warp()): looked at every
   [dim_poll_ms], the middle of the screen has left [before] and holds still
   since the look before. *)
let dim_scene_over before =
  let last = ref None and last_ms = ref neg_infinity in
  fun (m : Effects.measurements) ->
    let due = m.t_ms -. !last_ms >= float_of_int dim_poll_ms in
    if due then last_ms := m.t_ms;
    due && Option.fold ~none:false ~some:(dim_reading before last) (middle m)

let wait_out_dim before =
  match before with
  | None ->
      M.fail "lift_scene_stuck" "no screen before the step out of the lift"
  | Some before ->
      ignore
        (M.await_screen ~timeout_ms:warp_timeout_ms ~code:"lift_scene_stuck"
           "a still scene after the lift" (dim_scene_over before))

let walk_leg ~log facing { direction; tiles; warp } =
  if tiles = 0 || !facing <> direction then
    ignore (Effects.submit (Frlg_overworld.Route_legs.turn_tap direction));
  facing := direction;
  let before = Option.bind (Effects.read ()) middle in
  for tile = 1 to tiles do
    if tile = tiles && warp = Fade then step_into_fade direction
    else ignore (Effects.submit [ step_tap direction ])
  done;
  if warp = Dim then (
    wait_out_dim before;
    log "Lift: the dim fade out of the lift is over.")
