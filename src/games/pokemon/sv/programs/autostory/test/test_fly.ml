(* Overworld_menu.fly: the map's "Switching between Maps" tutorial page is
   closed with A before the region switch, as a press while it shows is
   dropped, and a page that never closes fails as map_failed; R is pressed
   until Map_region reads the route's region, at most twice (R cycles the
   unlocked maps), else map_failed; a route within one region presses no R. *)

open OUnit2
open Matchers
module OM = Sv_autostory.Overworld_menu
module Region = Sv_readers.Map_region

(* A fake game: Y opens the map on [start] with the tutorial page over it (when
   [tutorial_pages] > 0); A turns a page while one shows; R moves to the next
   map of [cycle] (the unlocked maps in R's order), read as [Some region]
   unless [unreadable]; once the pages are gone three As fly back to the
   overworld. *)
let fake_game ?(unreadable = false) ~cycle ~start ~tutorial_pages () =
  let clock = ref 0. in
  let pressed = ref [] in
  let map_open = ref false in
  let pages = ref 0 in
  let confirms = ref 0 in
  let region = ref start in
  let next r =
    let rec after = function
      | x :: y :: _ when x = r -> y
      | _ :: rest -> after rest
      | [] -> List.hd cycle
    in
    after cycle
  in
  let press button =
    pressed := button :: !pressed;
    match button with
    | Wire.Y ->
        map_open := true;
        pages := tutorial_pages
    | Wire.A when !map_open && !pages > 0 -> decr pages
    | Wire.A when !map_open ->
        incr confirms;
        if !confirms = 3 then map_open := false
    | Wire.R when !map_open -> region := next !region
    | _ -> ()
  in
  let submit commands =
    List.iter
      (function
        | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
        | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
            List.iter press buttons;
            clock := !clock +. float_of_int (hold_ms + cooldown_ms))
      commands
  in
  let read_screen () : OM.screen =
    if !map_open then
      {
        overworld = false;
        menu_open = false;
        map = (if !pages > 0 then Tutorial else Fixed);
        map_region = (if unreadable then None else Some !region);
      }
    else
      {
        overworld = true;
        menu_open = false;
        map = Not_shown;
        map_region = None;
      }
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

let to_paldea : Sv_rules.Fly_route.t =
  { switch_to = Some Paldea; stick = (0., -1.); hold_ms = 1000 }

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
         ])
