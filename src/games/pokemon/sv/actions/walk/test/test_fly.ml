(* Overworld_menu.fly: the cursor moved in the route's pulses; the map's "Switching between Maps" tutorial page is
   closed with A before the region switch, as a press while it shows is
   dropped, and a page that never closes fails as map_failed; R is pressed
   until Map_region reads the route's region, at most twice (R cycles the
   unlocked maps), else map_failed; a route within one region presses no R.
   Then A opens the menu at the cursor: "Fly here" is chosen and confirmed; a
   menu with no "Fly here" fails at once as fly_failed; a dropped A is pressed
   again while the map shows, at most three times, else fly_failed.
   Overworld_menu.fly_to_overlapping_flypoint: Y, ZL, then the same menu at the
   cursor (the player's spot): "Fly here" flies back to the overworld, a menu
   with no "Fly here" (no flypoint under the player) fails as fly_failed. *)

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
   back to the overworld. [sticks] records each stick press's hold and
   release. *)
let fake_game ?(unreadable = false) ?(menu = Place_menu.Fly_menu) ?(dropped = 0)
    ?(sticks = ref []) ~cycle ~start ~tutorial_pages () =
  let clock = ref 0. in
  let pressed = ref [] in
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
    | Menu -> stage := if menu = Place_menu.Fly_menu then Prompt else Map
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
    | _ -> ()
  in
  let submit commands =
    List.iter
      (function
        | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
        | Wire.Press { buttons; hold_ms; cooldown_ms; left_stick; _ } ->
            if Option.is_some left_stick then
              sticks := (hold_ms, cooldown_ms) :: !sticks;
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
    | Menu -> { on_map with place_menu = menu }
    | Prompt -> on_map
    | Overworld -> { on_map with overworld = true }
  in
  let steps : OM.game_steps =
    {
      read_screen;
      submit;
      now = (fun () -> !clock);
      failed = (fun code detail -> Engine_run.Failure.cause code detail);
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !pressed)

let south_pulse : Sv_rules.Fly_route.pulse =
  { stick = (0., -1.); hold_ms = 140 }

let to_paldea : Sv_rules.Fly_route.t =
  {
    switch_to = Some Paldea;
    east_px = 0.;
    north_px = -135.;
    pulses = [ south_pulse; south_pulse; south_pulse ];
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
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; A; R; A; A; A ])

let test_no_tutorial _ =
  let steps, pressed =
    fake_game ~cycle:two_maps ~start:Kitakami ~tutorial_pages:0 ()
  in
  assert_that (fly steps) is_ok;
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; R; A; A; A ])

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
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; R; A; A; A ])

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
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; R; R; A; A; A ])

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
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; A; A; A ])

let test_no_fly_here_fails_at_once _ =
  let steps, pressed =
    fake_game ~menu:Destination_menu ~cycle:two_maps ~start:Kitakami
      ~tutorial_pages:0 ()
  in
  assert_that (fly steps) (is_error_and_holds (equal_to "fly_failed"));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; R; A ])

let test_dropped_a_pressed_again _ =
  let steps, pressed =
    fake_game ~dropped:1 ~cycle:two_maps ~start:Kitakami ~tutorial_pages:0 ()
  in
  assert_that (fly steps) is_ok;
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; R; A; A; A; A ])

let test_no_menu_fails_after_three_as _ =
  let steps, pressed =
    fake_game ~dropped:10 ~cycle:two_maps ~start:Kitakami ~tutorial_pages:0 ()
  in
  assert_that (fly steps) (is_error_and_holds (equal_to "fly_failed"));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; R; A; A; A ])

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
           "a menu with no Fly here fails at once"
           >:: test_no_fly_here_fails_at_once;
           "a dropped A on the map is pressed again"
           >:: test_dropped_a_pressed_again;
           "no menu after three As fails" >:: test_no_menu_fails_after_three_as;
           "the overlapping flypoint: Y, ZL, Fly here"
           >:: test_overlapping_flypoint;
           "the overlapping flypoint after the map's tutorial page"
           >:: test_overlapping_after_tutorial;
           "no flypoint under the player fails"
           >:: test_no_overlapping_flypoint_fails;
         ])
