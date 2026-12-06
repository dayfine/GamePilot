open Swsh_readers
module Walk = Swsh_actions.Screen_walk

let motion_frame_of_measurements (m : Effects.measurements) : Walk.motion_frame
    =
  { at_ms = m.t_ms; flow = Overworld_flow.raw m }

let classify_dialog m : Walk.observation =
  match Dialog_box.read m with
  | White_dialog | Black_dialog -> Endpoint Dialog
  | No_dialog -> Overworld

let classify_walk m : Walk.observation =
  if Battle_menu.shown m then Battle
  else
    match Fade.read m with
    | Black -> Endpoint Fade_black
    | White -> Endpoint Fade_white
    | None -> classify_dialog m

let read_walk_screen () : Walk.screen =
  match Switch.Fresh_frame.read () with
  | None -> { at_ms = Effects.now (); observation = Unknown }
  | Some m -> { at_ms = m.t_ms; observation = classify_walk m }

let off_overworld m = classify_walk m <> Walk.Overworld

(* Every walk confirms control by opening and closing the X menu, whose
   bright fade-out is still on screen as the hold starts and reads as a white
   fade: a screen stop that saw it ended 03.02's walk at once, eight times in a
   row (2026-12-06). The screen stop waits this long into the hold. *)
let menu_fade_out_ms = 600.

let race_with_grace ~grace_ms cmd ~stop ~until_screen =
  let started = ref None in
  let screen_stop (m : Effects.measurements) =
    let t0 = Option.value !started ~default:m.t_ms in
    started := Some t0;
    until_screen && m.t_ms -. t0 >= grace_ms && off_overworld m
  in
  let stop m = stop (motion_frame_of_measurements m) || screen_stop m in
  match Effects.race [ cmd ] ~stop with
  | Effects.Finished _ -> Walk.Finished
  | Effects.Stopped m -> Walk.Stopped (motion_frame_of_measurements m)

let race_one = race_with_grace ~grace_ms:menu_fade_out_ms
