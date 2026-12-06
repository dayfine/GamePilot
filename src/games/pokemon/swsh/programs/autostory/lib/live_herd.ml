module Herd = Swsh_actions.Wooloo_herd
module Flock = Swsh_readers.Wooloo_flock

let not_field : Herd.look = { on_field = false; wool = []; player = None }

let player m =
  Option.map (fun (x, y) -> Swsh_actions.Wooloo_push.{ x; y }) (Flock.player m)

let look_at m : Herd.look =
  {
    on_field = Live_walk_screen.classify_walk m = Overworld;
    wool = Flock.wool m;
    player = player m;
  }

let look () =
  Option.fold ~none:not_field ~some:look_at (Switch.Fresh_frame.read ())

let wait wait_ms = ignore (Effects.submit [ Wire.Wait { wait_ms } ])

let hold ~heading_deg ~hold_ms =
  match
    Switch.Stick_tilt.tilt ~degrees:heading_deg ~duration_ms:hold_ms
      ~release_ms:0 ()
  with
  | Error detail -> Error (Engine_run.Failure.cause "herd_stick" detail)
  | Ok cmd ->
      ignore
        (Live_walk_screen.race_one cmd
           ~stop:(fun _ -> false)
           ~until_screen:true);
      Ok ()

(* A walk to a wall is the plans' [end: wall] walk: one leg that a motion-flow
   stall ends as arrival. Control was checked before the herd, so the walk
   does not check it again; a screen off the field stops it, and the next look
   ends the herd. *)
let wall_steps ~log : Swsh_actions.Screen_walk.game_steps =
  {
    submit = (fun cmd -> ignore (Effects.submit [ cmd ]));
    race = Live_walk_screen.race_one;
    confirm_control = (fun () -> Ok ());
    read_screen = Live_walk_screen.read_walk_screen;
    log;
  }

let walk_to_wall ~log ~heading_deg ~max_ms =
  let walk : Swsh_rules.walk =
    {
      legs = [ { angle_deg = heading_deg; walk_ms = max_ms } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
    }
  in
  match
    Swsh_actions.Screen_walk.run_step ~stop_on_stall:true (wall_steps ~log) walk
  with
  | Done -> Ok ()
  | Interrupted { cause = { code = "walk_stick"; _ } as cause; _ } ->
      Error cause
  | Interrupted { cause; _ } ->
      log ("SwSh herd: wall walk stopped: " ^ cause.detail);
      Ok ()

(* The X menu's bright fade-out reads as a white fade for a moment after it
   closes; the next look waits it out. *)
let menu_fade_out_ms = 600

let in_control menu_steps () =
  let free = Result.is_ok (Menu_control.confirm_control menu_steps) in
  if free then wait menu_fade_out_ms;
  free

let run ~picture ~log menu_steps herd =
  let steps : Herd.game_steps =
    {
      look;
      hold;
      walk_to_wall = walk_to_wall ~log;
      wait;
      in_control = in_control menu_steps;
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes (Flock.probes ~picture) (fun () ->
      Result.map ignore (Herd.run steps herd))
