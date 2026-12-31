let warp_fade_timeout_ms = 3000
let fade_up_timeout_ms = 5000

(* From a warp's fade coming up to the player taking input, when the game walks
   them out of a doorway: the door opens, then a walking tile. On mGBA the
   step ends 40 frames (667ms) after the fade reads as up, and a turn and a
   hold sent sooner lose tiles; the fork waits 1500ms after every warp. *)
let door_step_out_ms = 1000
let ( let* ) = Result.bind
let fail code text = Error (Pokemon_engine.Failure.cause code text)

let faded m =
  (Frlg_readers.Screen_facts.of_measurements m).fade
  <> Screen_state.Fade.No_fade

let fade_up () =
  match
    Effects.await ~timeout_ms:fade_up_timeout_ms (fun m -> not (faded m))
  with
  | Holds m -> Ok m
  | Timeout -> fail "fade_stuck" "the warp's fade did not come back up"

(* From the fade's first lit frame [lit] until the room stands still in full
   light ({!Warp_fade_in}). A screen never still by the timeout is long past
   any fade-in: the walk goes on. *)
let wait_fade_in ~log lit =
  let fade_in = Warp_fade_in.create lit in
  match
    Effects.await ~timeout_ms:fade_up_timeout_ms (Warp_fade_in.seen fade_in)
  with
  | Holds _ -> ()
  | Timeout -> log "Route: the screen never stood still after the warp."

(* A map preview's fades: a flash of white, then black, then the map; each
   watched for [watch_ms] from the one before coming up at [lit]. The last
   fade's first lit frame. *)
let rec wait_out_preview lit ~watch_ms =
  match Effects.await ~timeout_ms:watch_ms faded with
  | Holds _ ->
      let* lit = fade_up () in
      wait_out_preview lit ~watch_ms:Map_previews.fade_gap_ms
  | Timeout -> Ok lit

let warp_faded fade =
  if Grid_walker.Watch_along.fired fade then Ok ()
  else
    match Effects.await ~timeout_ms:warp_fade_timeout_ms faded with
    | Holds _ -> Ok ()
    | Timeout -> fail "no_warp_fade" "no fade after the hold onto the warp"

(* The step out is timed from the fade's first lit frame. *)
let step_out (lit : Effects.measurements) =
  let left_ms = lit.t_ms +. float_of_int door_step_out_ms -. Effects.now () in
  if left_ms > 0. then
    ignore
      (Effects.await ~timeout_ms:(int_of_float left_ms) (fun _ -> false)
        : Effects.awaited)

let wait_out ~log fade ~preview ~steps_out =
  let* () = warp_faded fade in
  let* lit = fade_up () in
  let* last =
    if preview then wait_out_preview lit ~watch_ms:Map_previews.watch_ms
    else Ok lit
  in
  wait_fade_in ~log last;
  if steps_out then step_out last;
  Ok ()

let wait_out_or_hold_again ~log ~hold_again fade ~preview ~steps_out =
  match wait_out ~log fade ~preview ~steps_out with
  | Error { Pokemon_engine.Failure.code = "no_warp_fade"; _ } ->
      log "Route: no fade after the hold onto the warp; held again.";
      wait_out ~log (hold_again ()) ~preview ~steps_out
  | r -> r
