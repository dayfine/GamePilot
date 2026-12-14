(* Marker_walk (the fork's overworld_navigation with STOP_MARKER and
   DIRECTIONAL_ONLY): the stick holds forward 20 s at a time and the player is
   realigned (Y, B, L) after each hold; the marker gone from the minimap for
   1.5 s on the overworld is reached; 40 s with no arrival, or a dialog box,
   fails as walk_failed; a wild battle is met, the player realigned, and the
   walk goes on while the marker shows, or ends when it has gone. *)

open OUnit2
open Matchers
module MW = Sv_walk.Marker_walk
module OM = Sv_walk.Overworld_menu

let frame_ms = 100.

(* A fake overworld: the marker shows until the stick has held forward
   [reach_ms]; a battle starts after [battle_at_ms] of walking and lasts until
   it is met; a dialog box shows after [dialog_at_ms]. Y opens the map, B
   closes it. *)
type world = {
  mutable clock : float;
  mutable walked : float;
  mutable battle : bool;
  mutable on_map : bool;
  mutable battles_met : int;
  mutable pressed : Wire.button list;
}

let duration = function
  | Wire.Wait { wait_ms } -> float_of_int wait_ms
  | Wire.Press { hold_ms; cooldown_ms; _ } ->
      float_of_int (hold_ms + cooldown_ms)

let walking cs =
  List.exists
    (function Wire.Press { left_stick = Some _; _ } -> true | _ -> false)
    cs

let fake ?battle_at_ms ?dialog_at_ms ?(gone_after_battle = false) ~reach_ms () =
  let w =
    {
      clock = 0.;
      walked = 0.;
      battle = false;
      on_map = false;
      battles_met = 0;
      pressed = [];
    }
  in
  let battle_due = ref battle_at_ms in
  let reached () =
    w.walked >= reach_ms || (gone_after_battle && w.battles_met > 0)
  in
  let frame () : MW.frame =
    let dialog =
      match dialog_at_ms with Some at -> w.walked >= at | None -> false
    in
    {
      overworld = (not w.battle) && not w.on_map;
      dialog;
      battle = w.battle;
      marker_shown = not (reached ());
      t_ms = w.clock;
    }
  in
  let tick ~moving =
    w.clock <- w.clock +. frame_ms;
    if moving && not w.battle then w.walked <- w.walked +. frame_ms;
    match !battle_due with
    | Some at when w.walked >= at ->
        battle_due := None;
        w.battle <- true
    | _ -> ()
  in
  let race cs ~stop =
    let total = List.fold_left (fun a c -> a +. duration c) 0. cs in
    let moving = walking cs in
    let rec go t =
      if t >= total then None
      else (
        tick ~moving;
        let f = frame () in
        if stop f then Some f else go (t +. frame_ms))
    in
    go 0.
  in
  let submit cs =
    List.iter
      (fun c ->
        w.clock <- w.clock +. duration c;
        match c with
        | Wire.Press { buttons; _ } ->
            w.pressed <- w.pressed @ buttons;
            List.iter
              (function
                | Wire.Y -> w.on_map <- true
                | Wire.B -> w.on_map <- false
                | _ -> ())
              buttons
        | Wire.Wait _ -> ())
      cs
  in
  let menu : OM.game_steps =
    {
      read_screen =
        (fun () ->
          {
            overworld = not w.on_map;
            menu_open = false;
            map = (if w.on_map then Fixed else Not_shown);
            map_region = None;
            place_menu = No_menu;
            dialog = No_dialog;
          });
      read_pokecenter_icons = (fun () -> []);
      read_fast_travel_icons = (fun () -> []);
      read_map_window = (fun () -> None);
      submit;
      now = (fun () -> w.clock);
      failed = (fun code detail -> Engine_run.Failure.cause code detail);
      log = ignore;
    }
  in
  let meet_wild_battle () =
    if w.battle then (
      w.battle <- false;
      w.battles_met <- w.battles_met + 1;
      Ok true)
    else Ok false
  in
  let steps : MW.game_steps =
    {
      race;
      menu;
      meet_wild_battle;
      failed = (fun code detail -> Engine_run.Failure.cause code detail);
      log = ignore;
    }
  in
  (steps, w)

let code r = Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) r
let buttons bs = String.concat " " (List.map Wire.string_of_button bs)

let test_reached_in_first_hold _ =
  let steps, w = fake ~reach_ms:8_000. () in
  assert_that (code (MW.until_reached steps)) is_ok;
  assert_that w.pressed (equal_to ~printer:buttons [])

let test_reached_after_a_realign _ =
  let steps, w = fake ~reach_ms:25_000. () in
  assert_that (code (MW.until_reached steps)) is_ok;
  assert_that w.pressed (equal_to ~printer:buttons [ Wire.Y; B; L ])

let test_not_reached_in_40_s _ =
  let steps, w = fake ~reach_ms:60_000. () in
  assert_that
    (code (MW.until_reached steps))
    (is_error_and_holds (equal_to "walk_failed"));
  assert_that w.pressed (equal_to ~printer:buttons [ Wire.Y; B; L; Y; B; L ])

let test_dialog_fails _ =
  let steps, _ = fake ~dialog_at_ms:3_000. ~reach_ms:8_000. () in
  assert_that
    (code (MW.until_reached steps))
    (is_error_and_holds (equal_to "walk_failed"))

let test_battle_then_walk_on _ =
  let steps, w = fake ~battle_at_ms:5_000. ~reach_ms:30_000. () in
  assert_that (code (MW.until_reached steps)) is_ok;
  assert_that w.battles_met (equal_to 1);
  (* The realign after the battle, then one after the first 20 s hold. *)
  assert_that w.pressed (equal_to ~printer:buttons [ Wire.Y; B; L; Y; B; L ])

let test_battle_marker_gone_is_reached _ =
  let steps, w =
    fake ~battle_at_ms:5_000. ~gone_after_battle:true ~reach_ms:60_000. ()
  in
  assert_that (code (MW.until_reached steps)) is_ok;
  assert_that w.battles_met (equal_to 1);
  assert_that w.walked (float_equal ~epsilon:1. 5_000.)

let frame ~overworld ~marker_shown t_ms : MW.frame =
  { overworld; dialog = false; battle = false; marker_shown; t_ms }

let test_gone_needs_1_5_s _ =
  let since = ref None in
  let seen f = MW.arrived ~since f in
  assert_that
    (seen (frame ~overworld:true ~marker_shown:false 0.))
    (equal_to false);
  assert_that
    (seen (frame ~overworld:true ~marker_shown:false 1_000.))
    (equal_to false);
  assert_that
    (seen (frame ~overworld:true ~marker_shown:true 1_200.))
    (equal_to false);
  assert_that
    (seen (frame ~overworld:true ~marker_shown:false 2_000.))
    (equal_to false);
  assert_that
    (seen (frame ~overworld:false ~marker_shown:false 3_000.))
    (equal_to false);
  assert_that
    (seen (frame ~overworld:true ~marker_shown:false 3_100.))
    (equal_to false);
  assert_that
    (seen (frame ~overworld:true ~marker_shown:false 4_600.))
    (equal_to true)

let () =
  run_test_tt_main
    ("marker_walk"
    >::: [
           "reached in the first hold" >:: test_reached_in_first_hold;
           "reached after a realign" >:: test_reached_after_a_realign;
           "not reached in 40 s: walk_failed" >:: test_not_reached_in_40_s;
           "a dialog box: walk_failed" >:: test_dialog_fails;
           "a battle, then on to the marker" >:: test_battle_then_walk_on;
           "a battle after which the marker is gone"
           >:: test_battle_marker_gone_is_reached;
           "the marker unread 1.5 s on the overworld" >:: test_gone_needs_1_5_s;
         ])
