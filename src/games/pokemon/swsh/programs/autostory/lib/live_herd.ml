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
      wait;
      in_control = in_control menu_steps;
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes (Flock.probes ~picture) (fun () ->
      Result.map ignore (Herd.run steps herd))
