module Herd = Swsh_actions.Wooloo_herd
module Monitor = Swsh_actions.Walk_monitor
module Flock = Swsh_readers.Wooloo_flock
module Mat = Swsh_readers.Wooloo_mat

let not_field : Herd.look =
  { on_field = false; wool = []; landed = 0; player = None }

let player m =
  Option.map (fun (x, y) -> Swsh_actions.Wooloo_push.{ x; y }) (Flock.player m)

let look_at m : Herd.look =
  let at_mat, in_pen =
    List.partition (Mat.beyond (Mat.read m)) (Flock.wool m)
  in
  {
    on_field = Live_walk_screen.classify_walk m = Overworld;
    wool = in_pen;
    landed = List.length at_mat;
    player = player m;
  }

let look () =
  Option.fold ~none:not_field ~some:look_at (Switch.Fresh_frame.read ())

let wait wait_ms = ignore (Effects.submit [ Wire.Wait { wait_ms } ])

(* The walk's stall check: a hold that stops moving ends early as stalled, and
   the time it moved is the monitor's forward progress. *)
let race_held cmd ~heading_deg ~hold_ms : Herd.held =
  let monitor =
    Monitor.create ~config:Monitor.default_config ~detect_wall_slide:false
      ~leg_index:0 ~heading_deg
  in
  let stalled = ref false in
  let stop frame =
    let stop = Monitor.step monitor frame in
    if stop then stalled := true;
    stop
  in
  ignore (Live_walk_screen.race_one cmd ~stop ~until_screen:true);
  let moved_ms =
    Option.fold ~none:(float_of_int hold_ms) ~some:float_of_int
      (Monitor.progress_ms monitor)
  in
  { moved_ms; stalled = !stalled }

let hold ~heading_deg ~hold_ms =
  match
    Switch.Stick_tilt.tilt ~degrees:heading_deg ~duration_ms:hold_ms
      ~release_ms:0 ()
  with
  | Error detail -> Error (Engine_run.Failure.cause "herd_stick" detail)
  | Ok cmd -> Ok (race_held cmd ~heading_deg ~hold_ms)

let run ~picture ~log ~clear_screen herd =
  let steps : Herd.game_steps =
    { look; hold; wait; clear_screen; now = Effects.now; log }
  in
  Effects.with_probes
    (Flock.probes ~picture @ Mat.probes ~picture)
    (fun () -> Result.map ignore (Herd.run steps herd))
