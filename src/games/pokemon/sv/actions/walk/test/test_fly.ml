(* Overworld_menu.back_to_overworld waits out the main menu's fade.
   Overworld_menu.fly: the cursor moved in the route's pulses (no map window
   reads here, so open loop; Map_pan's tests close the loop); the map's "Switching between Maps" tutorial page is
   closed with A before the region switch, as a press while it shows is
   dropped, and a page that never closes fails as map_failed; R is pressed
   until Map_region reads the route's region, at most twice (R cycles the
   unlocked maps), else map_failed; a route within one region presses no R.
   After the pulses the cursor is moved onto the nearest Pokémon Center icon
   within reach (a quarter of the route's move, 120 px at least), read again
   after each move, at most five moves; with none within reach on the map's
   box, the map is zoomed out one step (ZL) and read once more, zoomed back in
   (ZR) and the cursor moved onto the nearest found there; none at all leaves
   it. Then A opens the menu at the cursor: "Fly here" is
   chosen and confirmed; a menu with no "Fly here" is closed with B, the cursor
   moved onto the icon again and A pressed once more, then fly_failed; a
   dropped A is pressed again while the map shows, at most three times, else
   fly_failed.
   Overworld_menu.fly_to_overlapping_flypoint: Y, ZL, then the same menu at the
   cursor (the player's spot): "Fly here" flies back to the overworld, a menu
   with no "Fly here" (no flypoint under the player) fails as fly_failed, with
   no B and no move. *)

open OUnit2
open Matchers
module OM = Sv_walk.Overworld_menu
module Region = Sv_readers.Map_region
module Place_menu = Sv_readers.Map_place_menu

type stage = Overworld | Map | Menu | Prompt

(* A fake game: Y opens the map on [start] with the tutorial page over it (when
   [tutorial_pages] > 0); A turns a page while one shows; R moves to the next
   map of [cycle] (the unlocked maps in R's order), read as [Some region]
   unless [unreadable]; once the pages are gone A opens [menu] at the cursor
   (the first [dropped] As do nothing), A on a fly menu shows the "Fly to this
   spot?" prompt (on the other, back to the map), and A on the prompt flies
   back to the overworld; B on a menu closes it. [sticks] records each stick
   press's hold and release.

   With [icon] set, a Pokémon Center's offset from the cursor in map px (east,
   north): each stick pulse moves the map as Fly_route's hold model says for a
   hold [speed] times as long (in its 10 px steps); the icon reads at its spot
   of the 1080p frame (the cursor at its centre) while the map shows, but for the first [missed] reads; A's menu
   offers "Fly here" when the cursor is within 6 px of it (half the icon), and
   [menu] is not used. With [fast_travel], the icon is a fast-travel icon,
   which only the fast-travel read sees. An icon reads only inside the
   reader's box of the map (x 378 to 1680, y 196 to 879), and ZL shows the map
   2.4 times smaller around the cursor until ZR.

   A fly to a fast-travel place puts the cursor on a fast-travel icon instead
   (a watchtower's), as the fork's fly to a fast-travel point. *)
let fake_game ?(unreadable = false) ?(menu = Place_menu.Fly_menu) ?(dropped = 0)
    ?(sticks = ref []) ?(icon = ref None) ?(speed = 1.) ?(missed = 0)
    ?(fast_travel = false) ?(close_map_on_read = None) ~cycle ~start
    ~tutorial_pages () =
  let clock = ref 0. in
  let misses = ref missed in
  let icon_reads = ref 0 in
  let on_icon () =
    match !icon with
    | Some (e, n) -> Float.abs e <= 6. && Float.abs n <= 6.
    | None -> false
  in
  let menu () =
    match !icon with
    | None -> menu
    | Some _ -> if on_icon () then Place_menu.Fly_menu else Destination_menu
  in
  let move_map (sx, sy) hold_ms =
    let hold_ms = Float.to_int (speed *. float_of_int hold_ms) in
    let px = Sv_rules.Fly_route.moved_px ~hold_ms in
    icon := Option.map (fun (e, n) -> (e -. (sx *. px), n -. (sy *. px))) !icon
  in
  let pressed = ref [] in
  let zoom = ref 1. in
  let stage = ref Overworld in
  let pages = ref 0 in
  let drops = ref dropped in
  let region = ref start in
  let next r =
    let rec after = function
      | x :: y :: _ when x = r -> y
      | _ :: rest -> after rest
      | [] -> List.hd cycle
    in
    after cycle
  in
  let press_a () =
    match !stage with
    | Map when !pages > 0 -> decr pages
    | Map when !drops > 0 -> decr drops
    | Map -> stage := Menu
    | Menu -> stage := if menu () = Place_menu.Fly_menu then Prompt else Map
    | Prompt -> stage := Overworld
    | Overworld -> ()
  in
  let press button =
    pressed := button :: !pressed;
    match button with
    | Wire.Y ->
        stage := Map;
        pages := tutorial_pages
    | Wire.A -> press_a ()
    | Wire.R when !stage = Map -> region := next !region
    | Wire.ZL when !stage = Map -> zoom := 2.4
    | Wire.ZR when !stage = Map -> zoom := 1.
    | Wire.B when !stage = Menu -> stage := Map
    | _ -> ()
  in
  let submit commands =
    List.iter
      (function
        | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
        | Wire.Press { buttons; hold_ms; cooldown_ms; left_stick; _ } ->
            Option.iter
              (fun stick ->
                sticks := (hold_ms, cooldown_ms) :: !sticks;
                move_map (stick : Wire.stick :> float * float) hold_ms)
              left_stick;
            List.iter press buttons;
            clock := !clock +. float_of_int (hold_ms + cooldown_ms))
      commands
  in
  let on_map : OM.screen =
    {
      overworld = false;
      menu_open = false;
      map = Not_shown;
      map_region = None;
      place_menu = No_menu;
      dialog = No_dialog;
    }
  in
  let read_screen () : OM.screen =
    match !stage with
    | Map ->
        {
          on_map with
          map = (if !pages > 0 then Tutorial else Fixed);
          map_region = (if unreadable then None else Some !region);
        }
    | Menu -> { on_map with place_menu = menu () }
    | Prompt -> on_map
    | Overworld -> { on_map with overworld = true }
  in
  let read_icons () : Sv_readers.Map_pokecenter_icons.icon list option =
    incr icon_reads;
    (match close_map_on_read with
    | Some at when !icon_reads >= at -> stage := Overworld
    | _ -> ());
    if !stage <> Map then None
    else if !misses > 0 then (
      decr misses;
      Some [])
    else
      match !icon with
      | None -> Some []
      | Some (e, n) ->
          let x = 960. +. (3. *. e /. !zoom)
          and y = 540. -. (3. *. n /. !zoom) in
          if x >= 378. && x <= 1680. && y >= 196. && y <= 879. then
            Some [ { x; y } ]
          else Some []
  in
  let read_pokecenter_icons () =
    if fast_travel then if !stage = Map then Some [] else None
    else read_icons ()
  in
  let read_fast_travel_icons () =
    if fast_travel then read_icons ()
    else if !stage = Map then Some []
    else None
  in
  let steps : OM.game_steps =
    {
      read_screen;
      read_pokecenter_icons;
      read_fast_travel_icons;
      read_map_window = (fun () -> None);
      submit;
      now = (fun () -> !clock);
      failed = (fun code detail -> Engine_run.Failure.cause code detail);
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !pressed)

(* The main menu fades over the overworld after B: both read for a while.
   back_to_overworld is done only once the menu is gone, so a Plus right after
   does not land on it. [fading] is how many reads still show the menu. *)
let test_back_waits_for_the_menu_to_fade _ =
  let fading = ref 3 and reads = ref 0 in
  let read_screen () : OM.screen =
    incr reads;
    let menu_open = !fading > 0 in
    if menu_open then decr fading;
    {
      overworld = true;
      menu_open;
      map = Not_shown;
      map_region = None;
      place_menu = No_menu;
      dialog = No_dialog;
    }
  in
  let clock = ref 0. in
  let steps : OM.game_steps =
    {
      read_screen;
      read_pokecenter_icons = (fun () -> Some []);
      read_fast_travel_icons = (fun () -> Some []);
      read_map_window = (fun () -> None);
      submit =
        List.iter (function
          | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
          | Wire.Press { hold_ms; cooldown_ms; _ } ->
              clock := !clock +. float_of_int (hold_ms + cooldown_ms));
      now = (fun () -> !clock);
      failed = (fun code detail -> Engine_run.Failure.cause code detail);
      log = ignore;
    }
  in
  assert_that (OM.back_to_overworld steps ~gap_ms:800) is_ok;
  assert_that !reads (equal_to ~printer:string_of_int 4)

let south_pulse : Sv_rules.Fly_route.pulse =
  { stick = (0., -1.); hold_ms = 140 }

let to_paldea : Sv_rules.Fly_route.t =
  {
    switch_to = Some Paldea;
    east_px = 0.;
    north_px = -135.;
    pulses = [ south_pulse; south_pulse; south_pulse ];
    snap_to = Pokecenter;
  }

let fly ?(route = to_paldea) steps =
  OM.fly steps ~zoom:Keep_zoom ~route
  |> Result.map_error (fun (cause : Engine_run.Failure.cause) -> cause.code)

let two_maps = [ Region.Paldea; Kitakami ]
let three_maps = [ Region.Blueberry; Paldea; Kitakami ]
let buttons bs = String.concat " " (List.map Wire.string_of_button bs)

let test_tutorial_closed_before_switch _ =
  let steps, pressed =
    fake_game ~cycle:two_maps ~start:Kitakami ~tutorial_pages:1 ()
  in
  assert_that (fly steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; A; R; ZL; ZR; A; A; A ])

let test_no_tutorial _ =
  let steps, pressed =
    fake_game ~cycle:two_maps ~start:Kitakami ~tutorial_pages:0 ()
  in
  assert_that (fly steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; R; ZL; ZR; A; A; A ])

let test_tutorial_that_stays_fails _ =
  let steps, _ =
    fake_game ~cycle:two_maps ~start:Kitakami ~tutorial_pages:10 ()
  in
  assert_that (fly steps) (is_error_and_holds (equal_to "map_failed"))

let test_one_r_from_blueberry _ =
  let steps, pressed =
    fake_game ~cycle:three_maps ~start:Blueberry ~tutorial_pages:0 ()
  in
  assert_that (fly steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; R; ZL; ZR; A; A; A ])

(* Each pulse is held and released 250 ms before the next; the last 800 ms
   before A. *)
let test_pulses_released_between _ =
  let sticks = ref [] in
  let steps, _ =
    fake_game ~sticks ~cycle:two_maps ~start:Paldea ~tutorial_pages:0 ()
  in
  assert_that (fly ~route:{ to_paldea with switch_to = None } steps) is_ok;
  assert_that (List.rev !sticks)
    (equal_to [ (140, 250); (140, 250); (140, 800) ])

let test_two_rs_from_kitakami _ =
  let steps, pressed =
    fake_game ~cycle:three_maps ~start:Kitakami ~tutorial_pages:0 ()
  in
  assert_that (fly steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; R; R; ZL; ZR; A; A; A ])

let test_unread_region_fails _ =
  let steps, pressed =
    fake_game ~unreadable:true ~cycle:three_maps ~start:Kitakami
      ~tutorial_pages:0 ()
  in
  assert_that (fly steps) (is_error_and_holds (equal_to "map_failed"));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; R; R ])

let test_same_region_no_r _ =
  let steps, pressed =
    fake_game ~cycle:two_maps ~start:Paldea ~tutorial_pages:0 ()
  in
  let route = { to_paldea with switch_to = None } in
  assert_that (fly ~route steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; ZL; ZR; A; A; A ])

let test_no_fly_here_fails_on_the_second _ =
  let steps, pressed =
    fake_game ~menu:Destination_menu ~cycle:two_maps ~start:Kitakami
      ~tutorial_pages:0 ()
  in
  assert_that (fly steps) (is_error_and_holds (equal_to "fly_failed"));
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; R; ZL; ZR; A; B; ZL; ZR; A ])

(* A route of no pulses within Paldea: the cursor stays where the map opens. *)
let in_place : Sv_rules.Fly_route.t =
  {
    switch_to = None;
    east_px = 0.;
    north_px = 0.;
    pulses = [];
    snap_to = Pokecenter;
  }

let snap_game ?speed ?missed ?fast_travel ?(sticks = ref []) start =
  let icon = ref (Some start) in
  let steps, pressed =
    fake_game ~sticks ~icon ?speed ?missed ?fast_travel ~cycle:[ Region.Paldea ]
      ~start:Paldea ~tutorial_pages:0 ()
  in
  (steps, pressed, icon)

let within_icon = function
  | Some (e, n) -> Float.abs e <= 5. && Float.abs n <= 5.
  | None -> false

(* A long fly's miss: the target Center 29 px east and 27 px north. *)
let test_snap_onto_icon _ =
  let sticks = ref [] in
  let steps, pressed, icon = snap_game ~sticks (29., 27.) in
  assert_that (fly ~route:in_place steps) is_ok;
  assert_bool "on the icon" (within_icon !icon);
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; A; A; A ]);
  assert_that (List.length !sticks) (equal_to ~printer:string_of_int 2)

(* The stick moves the map a quarter more than the model: the reads after
   each move bring the cursor back within 5 moves. *)
let test_snap_converges_when_fast _ =
  let sticks = ref [] in
  let steps, _, icon = snap_game ~speed:1.25 ~sticks (14., -57.) in
  assert_that (fly ~route:in_place steps) is_ok;
  assert_bool "on the icon" (within_icon !icon);
  assert_bool "at most 5 moves" (List.length !sticks <= 5 * 2)

(* 05.19's miss: the watchtower's fast-travel icon 22 px west and 20 px south
   of the cursor; a fly to a fast-travel place snaps onto it. *)
let test_snap_onto_fast_travel _ =
  let sticks = ref [] in
  let steps, pressed, icon = snap_game ~fast_travel:true ~sticks (-22., -20.) in
  let route = { in_place with snap_to = Fast_travel } in
  assert_that (fly ~route steps) is_ok;
  assert_bool "on the icon" (within_icon !icon);
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; A; A; A ])

(* A fly to a Center does not read fast-travel icons: the one by the cursor is
   left and the fly fails. *)
let test_center_fly_ignores_fast_travel _ =
  let sticks = ref [] in
  let steps, _, _ = snap_game ~fast_travel:true ~sticks (-22., -20.) in
  assert_that
    (fly ~route:in_place steps)
    (is_error_and_holds (equal_to "fly_failed"));
  assert_that !sticks (equal_to [])

let test_on_icon_no_move _ =
  let sticks = ref [] in
  let steps, pressed, _ = snap_game ~sticks (2., -3.) in
  assert_that (fly ~route:in_place steps) is_ok;
  assert_that !sticks (equal_to []);
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; A; A; A ])

(* 11.03 testing-13's short fly ended by Cascarrafa, its Centers 142 and 151
   px off: out of a short fly's reach, zoomed out too, so left. *)
let test_icon_out_of_reach_left _ =
  let sticks = ref [] in
  let steps, pressed, _ = snap_game ~sticks (147., 36.) in
  assert_that
    (fly ~route:in_place steps)
    (is_error_and_holds (equal_to "fly_failed"));
  assert_that !sticks (equal_to []);
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; ZL; ZR; A; B; ZL; ZR; A ])

(* 12.01's fly from Glaseado Gym to West Province (Area One) Central, 1073 px
   west and 937 px south (console A, 2026-12-11). *)
let to_area_one_central : Sv_rules.Fly_route.t =
  {
    switch_to = None;
    east_px = -1073.;
    north_px = -937.;
    pulses = Sv_rules.Fly_route.pulses ~east_px:(-1073.) ~north_px:(-937.);
    snap_to = Pokecenter;
  }

(* The stick moved the map a tenth more than the model, as in 12.01 testing-34
   and 35: the Center 107 px east and 94 px north of the cursor, in the map's
   box but past 120 px, is taken. *)
let test_long_fly_far_off _ =
  let sticks = ref [] in
  let steps, pressed, icon = snap_game ~speed:1.1 ~sticks (-1073., -937.) in
  assert_that (fly ~route:to_area_one_central steps) is_ok;
  assert_bool "on the icon" (within_icon !icon);
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; A; A; A ])

(* A fifth more, as 12.01 testing-32's cursor out at sea: the Center 215 px
   east and 187 px north, past the map's box, is found zoomed out. *)
let test_long_fly_past_the_box _ =
  let sticks = ref [] in
  let steps, pressed, icon = snap_game ~speed:1.2 ~sticks (-1073., -937.) in
  assert_that (fly ~route:to_area_one_central steps) is_ok;
  assert_bool "on the icon" (within_icon !icon);
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; ZL; ZR; A; A; A ])

(* 12.01's move in at most 17 pulses (it was 43 of 150 ms). *)
let test_long_fly_few_pulses _ =
  let sticks = ref [] in
  let steps, _, _ = snap_game ~sticks (-1073., -937.) in
  assert_that (fly ~route:to_area_one_central steps) is_ok;
  assert_bool
    (Printf.sprintf "%d stick holds" (List.length !sticks))
    (List.length !sticks <= 17)

(* The stick does not move the map: the snap gives up after 5 moves, and
   again after B. *)
let test_snap_gives_up_after_five _ =
  let sticks = ref [] in
  let steps, _, _ = snap_game ~speed:0. ~sticks (40., 0.) in
  assert_that
    (fly ~route:in_place steps)
    (is_error_and_holds (equal_to "fly_failed"));
  assert_that (List.length !sticks) (equal_to ~printer:string_of_int 10)

(* The first read and the zoomed-out one miss the icon: A opens a menu with no
   Fly here, B closes it, the icon reads and the cursor moves onto it. *)
let test_icon_found_after_b _ =
  let steps, pressed, icon = snap_game ~missed:2 (29., 27.) in
  assert_that (fly ~route:in_place steps) is_ok;
  assert_bool "on the icon" (within_icon !icon);
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; ZL; ZR; A; B; A; A; A ])

let test_dropped_a_pressed_again _ =
  let steps, pressed =
    fake_game ~dropped:1 ~cycle:two_maps ~start:Kitakami ~tutorial_pages:0 ()
  in
  assert_that (fly steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; R; ZL; ZR; A; A; A; A ])

let test_no_menu_fails_after_three_as _ =
  let steps, pressed =
    fake_game ~dropped:10 ~cycle:two_maps ~start:Kitakami ~tutorial_pages:0 ()
  in
  assert_that (fly steps) (is_error_and_holds (equal_to "fly_failed"));
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; R; ZL; ZR; A; A; A ])

let fly_in_place steps =
  OM.fly_to_overlapping_flypoint steps
  |> Result.map_error (fun (cause : Engine_run.Failure.cause) -> cause.code)

let test_overlapping_flypoint _ =
  let steps, pressed =
    fake_game ~cycle:two_maps ~start:Paldea ~tutorial_pages:0 ()
  in
  assert_that (fly_in_place steps) is_ok;
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; ZL; A; A; A ])

let test_overlapping_after_tutorial _ =
  let steps, pressed =
    fake_game ~cycle:two_maps ~start:Paldea ~tutorial_pages:1 ()
  in
  assert_that (fly_in_place steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; A; ZL; A; A; A ])

let test_no_overlapping_flypoint_fails _ =
  let steps, pressed =
    fake_game ~menu:Destination_menu ~cycle:two_maps ~start:Paldea
      ~tutorial_pages:0 ()
  in
  assert_that (fly_in_place steps) (is_error_and_holds (equal_to "fly_failed"));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; ZL; A ])

(* If the map closes before Pokecenter_snap reads icons, the snap stops at
   once: no zoom, no stick moves, no A in the overworld. *)
let test_map_closes_before_snap_fails _ =
  let sticks = ref [] in
  let steps, pressed =
    fake_game ~sticks
      ~icon:(ref (Some (29., 27.)))
      ~close_map_on_read:(Some 1) ~cycle:[ Region.Paldea ] ~start:Paldea
      ~tutorial_pages:0 ()
  in
  assert_that
    (fly ~route:in_place steps)
    (is_error_and_holds (equal_to "map_failed"));
  assert_that !sticks (equal_to []);
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y ])

(* If the map closes while zoomed out looking wider, no ZR or A is pressed in
   the overworld. *)
let test_map_closes_while_zoomed_out_fails _ =
  let sticks = ref [] in
  let steps, pressed =
    fake_game ~sticks ~close_map_on_read:(Some 2) ~cycle:[ Region.Paldea ]
      ~start:Paldea ~tutorial_pages:0 ()
  in
  assert_that
    (fly ~route:in_place steps)
    (is_error_and_holds (equal_to "map_failed"));
  assert_that !sticks (equal_to []);
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; ZL ])

let () =
  run_test_tt_main
    ("SV fly"
    >::: [
           "the tutorial page is closed before R"
           >:: test_tutorial_closed_before_switch;
           "no tutorial: Y, R, then the confirms" >:: test_no_tutorial;
           "a tutorial that stays fails as map_failed"
           >:: test_tutorial_that_stays_fails;
           "one R from Blueberry reaches Paldea" >:: test_one_r_from_blueberry;
           "two Rs from Kitakami reach Paldea past Blueberry"
           >:: test_two_rs_from_kitakami;
           "a region never read fails after two Rs" >:: test_unread_region_fails;
           "a fly within one region presses no R" >:: test_same_region_no_r;
           "the cursor moves in pulses, released between"
           >:: test_pulses_released_between;
           "a menu with no Fly here: B, A again, then fails"
           >:: test_no_fly_here_fails_on_the_second;
           "the cursor is moved onto the nearest Center" >:: test_snap_onto_icon;
           "a fly to a fast-travel place ends on its icon"
           >:: test_snap_onto_fast_travel;
           "a fly to a Center reads no fast-travel icon"
           >:: test_center_fly_ignores_fast_travel;
           "a fast stick still ends on the Center"
           >:: test_snap_converges_when_fast;
           "a cursor on the Center is not moved" >:: test_on_icon_no_move;
           "a Center out of reach is left, zoomed out too"
           >:: test_icon_out_of_reach_left;
           "12.01: a Center 142 px off after a long fly is taken"
           >:: test_long_fly_far_off;
           "12.01: a Center past the map's box is found zoomed out"
           >:: test_long_fly_past_the_box;
           "12.01: the long move in at most 17 stick holds"
           >:: test_long_fly_few_pulses;
           "the snap gives up after 5 moves" >:: test_snap_gives_up_after_five;
           "a Center missed before A is found after B"
           >:: test_icon_found_after_b;
           "map closing before snap stops without ZL, sticks or A"
           >:: test_map_closes_before_snap_fails;
           "map closing while zoomed out stops without ZR or A"
           >:: test_map_closes_while_zoomed_out_fails;
           "a dropped A on the map is pressed again"
           >:: test_dropped_a_pressed_again;
           "no menu after three As fails" >:: test_no_menu_fails_after_three_as;
           "the overlapping flypoint: Y, ZL, Fly here"
           >:: test_overlapping_flypoint;
           "the overlapping flypoint after the map's tutorial page"
           >:: test_overlapping_after_tutorial;
           "no flypoint under the player fails"
           >:: test_no_overlapping_flypoint_fails;
           "B back waits for the main menu to fade"
           >:: test_back_waits_for_the_menu_to_fade;
         ])
