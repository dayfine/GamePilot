(* Place_marker (the fork's place_marker_offset_from_flypoint): the push the
   fork works out for an icon read off the spot (half tilt toward it, a quarter
   of that within 31.6 px, held 8 ms a tick, a 500 ms wait when still far after
   attempt 4, none once within 1.01 px); the nearest icon to the spot is the
   one pushed; and a whole event on a fake map: Y, the zoom, the nudge, pushes
   that bring the icon onto the spot, A, A and B back; with no icon, the event
   tries again until 2 minutes have passed, then marker_failed. *)

open OUnit2
open Matchers
module PM = Sv_walk.Place_marker
module OM = Sv_walk.Overworld_menu

let spot ?(zoom = Sv_rules.Action.Keep_zoom) ?(nudge_ms = 0) at :
    Sv_rules.Action.marker_spot =
  { flypoint = Pokecenter; zoom; nudge_stick = (-1., 1.); nudge_ms; at }

let at = (0.5, 0.3)

(* A corner [dx], [dy] frame px from [at]. *)
let corner dx dy =
  (0.5 +. (dx /. PM.frame_width), 0.3 +. (dy /. PM.frame_height))

let stick_of = Option.map (fun (p : PM.cursor_push) -> p.stick)
let near = float_equal ~epsilon:1e-6

let test_far_push_half_tilt _ =
  let push = PM.push_toward ~at ~attempt:0 (corner 300. 400.) in
  assert_that push
    (is_some_and
       (all_of
          [
            field (fun (p : PM.cursor_push) -> fst p.stick) (near 0.3);
            field (fun (p : PM.cursor_push) -> snd p.stick) (near (-0.4));
            (* 500 px * 0.29 = 145 ticks of 8 ms. *)
            field (fun (p : PM.cursor_push) -> p.hold_ms) (equal_to 1160);
            field (fun (p : PM.cursor_push) -> p.settle_ms) (equal_to 240);
          ]))

let test_near_push_quarter_tilt _ =
  let push = PM.push_toward ~at ~attempt:0 (corner 20. 0.) in
  assert_that (stick_of push) (is_some_and (field fst (near 0.125)));
  (* 20 px * 0.1 = 2 ticks, 3 at least. *)
  assert_that push
    (is_some_and (field (fun (p : PM.cursor_push) -> p.hold_ms) (equal_to 24)))

let test_on_spot_no_push _ =
  assert_that (PM.push_toward ~at ~attempt:0 (corner 1. 0.)) is_none

let test_bounce_wait_after_attempt_four _ =
  let settle attempt =
    Option.map
      (fun (p : PM.cursor_push) -> p.settle_ms)
      (PM.push_toward ~at ~attempt (corner 50. 0.))
  in
  assert_that (settle 4) (is_some_and (equal_to 240));
  assert_that (settle 5) (is_some_and (equal_to 740))

let test_nearest_to_spot _ =
  assert_that
    (PM.nearest ~at [ corner 400. 0.; corner (-30.) 10.; corner 0. 200. ])
    (is_some_and (equal_to (corner (-30.) 10.)))

type stage = Overworld | Map

(* A fake map: Y opens it, B closes it, A counts. The Center's icon reads at
   [icon] (frame px, its centre) while the map shows; a stick held moves it
   against the cursor, [speed] px per ms at full tilt. [icon = None]: no
   Center on the map. *)
let fake_map ?(speed = 0.8) icon =
  let clock = ref 0. and stage = ref Overworld and pressed = ref [] in
  let icon = ref icon and a_presses = ref 0 in
  let move (sx, sy) hold_ms =
    let d = speed *. float_of_int hold_ms in
    icon := Option.map (fun (x, y) -> (x -. (sx *. d), y +. (sy *. d))) !icon
  in
  let press = function
    | Wire.Y -> stage := Map
    | Wire.B -> stage := Overworld
    | Wire.A when !stage = Map -> incr a_presses
    | _ -> ()
  in
  let submit =
    List.iter (function
      | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
      | Wire.Press { buttons; hold_ms; cooldown_ms; left_stick; _ } ->
          Option.iter
            (fun s -> move (s : Wire.stick :> float * float) hold_ms)
            left_stick;
          pressed := buttons @ !pressed;
          List.iter press buttons;
          clock := !clock +. float_of_int (hold_ms + cooldown_ms))
  in
  let read_screen () : OM.screen =
    {
      overworld = !stage = Overworld;
      menu_open = false;
      map = (if !stage = Map then Fixed else Not_shown);
      map_region = None;
      place_menu = No_menu;
      dialog = No_dialog;
    }
  in
  let read_pokecenter_icons () : Sv_readers.Map_pokecenter_icons.icon list =
    match !icon with Some (x, y) when !stage = Map -> [ { x; y } ] | _ -> []
  in
  let steps : OM.game_steps =
    {
      read_screen;
      read_pokecenter_icons;
      read_fast_travel_icons = (fun () -> []);
      read_map_window = (fun () -> None);
      submit;
      now = (fun () -> !clock);
      failed = (fun code detail -> Engine_run.Failure.cause code detail);
      log = ignore;
    }
  in
  (steps, icon, a_presses, fun () -> List.rev !pressed)

let code r = Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) r
let buttons bs = String.concat " " (List.map Wire.string_of_button bs)

let test_icon_pushed_onto_spot _ =
  (* The spot's corner is (960, 324); the icon's centre starts 260 px right
     and 140 px below it. *)
  let steps, icon, a_presses, pressed = fake_map (Some (1238., 482.)) in
  assert_that (code (PM.run steps (spot ~zoom:Zoom_out ~nudge_ms:240 at))) is_ok;
  assert_that !icon
    (is_some_and
       (all_of
          [
            field fst (float_equal ~epsilon:3. 978.);
            field snd (float_equal ~epsilon:3. 342.);
          ]));
  assert_that !a_presses (equal_to 2);
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; ZL; A; A; B ])

let test_no_icon_fails_after_two_minutes _ =
  let steps, _, a_presses, pressed = fake_map None in
  assert_that
    (code (PM.run steps (spot at)))
    (is_error_and_holds (equal_to "marker_failed"));
  assert_that !a_presses (equal_to 0);
  assert_that (List.mem Wire.B (pressed ())) (equal_to true)

let () =
  run_test_tt_main
    ("place_marker"
    >::: [
           "a far icon: half tilt toward it" >:: test_far_push_half_tilt;
           "a near icon: a quarter of that" >:: test_near_push_quarter_tilt;
           "on the spot: no push" >:: test_on_spot_no_push;
           "a wait after attempt 4 while far"
           >:: test_bounce_wait_after_attempt_four;
           "the icon nearest the spot is pushed" >:: test_nearest_to_spot;
           "the icon is pushed onto the spot" >:: test_icon_pushed_onto_spot;
           "no icon: marker_failed after 2 minutes"
           >:: test_no_icon_fails_after_two_minutes;
         ])
