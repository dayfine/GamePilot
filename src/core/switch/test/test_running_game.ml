(* Which game runs, read on HOME (Running_game.check): the run's game passes;
   another game's title, or none known, fails naming what was read (console A,
   2026-12-05: a Violet run played Scarlet's save). HOME, the title, the game
   seen to be open, then into it; a refused run stays on HOME. On fake game
   steps, and the live steps on a scripted console (Scripted_home). *)

open Switch
open OUnit2
open Matchers

type outcome = {
  result : (unit, string) result;
  steps : string list;
  logged : string list;
}

let checked ?(is_open = Ok true) ?(home = Ok ()) ?(back = Ok ()) running =
  let steps = ref [] and lines = ref [] in
  let step s = steps := s :: !steps in
  let game_steps : Running_game.game_steps =
    {
      light_home =
        (fun () ->
          step "home";
          home);
      running_title =
        (fun () ->
          step "read";
          running);
      game_open =
        (fun () ->
          step "open?";
          is_open);
      back_to_open_game =
        (fun () ->
          step "resume";
          back);
      log = (fun l -> lines := l :: !lines);
    }
  in
  let result = Running_game.check game_steps ~name:"Pokémon Violet" in
  { result; steps = List.rev !steps; logged = List.rev !lines }

let is_result =
  equal_to ~printer:(function Ok () -> "Ok ()" | Error e -> "Error " ^ e)

let is_strings = equal_to ~printer:(String.concat "; ")
let is_text = equal_to ~printer:Fun.id

let test_runs_game _ =
  let o = checked (Some "Pokémon Violet") in
  assert_that o.result (is_result (Ok ()));
  assert_that o.steps (is_strings [ "home"; "read"; "open?"; "resume" ]);
  assert_that o.logged (is_strings [ "[Game] Pokémon Violet runs." ])

let refused ?is_open ?home running ~steps ~error =
  let o = checked ?is_open ?home running in
  assert_that o.result (is_result (Error error));
  assert_that o.steps (is_strings steps);
  assert_that o.logged (is_strings [ "[Game] " ^ error ])

let test_other_title _ =
  refused (Some "Pokémon Scarlet") ~steps:[ "home"; "read" ]
    ~error:
      "HOME's cursor is on Pokémon Scarlet, not Pokémon Violet: start Pokémon \
       Violet (its save at the checkpoint's start) and run again"

let test_no_known_title _ =
  refused None ~steps:[ "home"; "read" ]
    ~error:
      "no known game's title shows over the cursor's tile on HOME: cannot tell \
       that it is Pokémon Violet"

let test_none_open _ =
  refused ~is_open:(Ok false) (Some "Pokémon Violet")
    ~steps:[ "home"; "read"; "open?" ]
    ~error:
      "no game is open on HOME: start Pokémon Violet (its save at the \
       checkpoint's start) and run again"

let test_popup_stays _ =
  refused ~is_open:(Error "the popup stayed") (Some "Pokémon Violet")
    ~steps:[ "home"; "read"; "open?" ]
    ~error:"the popup stayed"

let test_home_not_reached _ =
  refused ~home:(Error "the HOME menu did not show") None ~steps:[ "home" ]
    ~error:"the HOME menu did not show"

let test_not_back _ =
  let not_back = "the game did not show after A on HOME" in
  assert_that (checked ~back:(Error not_back) (Some "Pokémon Violet")).result
    (is_result (Error not_back))

(* The live steps on a scripted console: FireRed's tile, whose title stands in
   for the run's game. *)
module S = Scripted_home

let live_console ?(is_open = true) ?(xs_lost = 0) ?(b_lost = false)
    ?(home_lost = false) ?(flicker = false) () =
  let xs = ref 0 in
  fun t b screen ->
    let show after s = S.show t ~after s in
    match (b, screen) with
    | Wire.Home, (S.Game | S.Close_popup) ->
        if not home_lost then show 600 S.Home_fire_red_last
    | Wire.X, S.Home_fire_red_last when is_open ->
        incr xs;
        if !xs > xs_lost then show 300 S.Close_popup
    | Wire.B, S.Close_popup -> if not b_lost then show 300 S.Home_fire_red_last
    | Wire.B, S.Home_dimmed -> show 300 S.Home_fire_red_last
    | Wire.A, S.Home_fire_red_last when is_open ->
        show 300 S.Game;
        if flicker then (
          show 600 S.Black;
          show 1000 S.Game)
    | Wire.A, S.Home_fire_red_last -> show 300 S.User_select
    | _ -> ()

let live ?title start react =
  let picture = Fire_red.nso_gba_picture and tile = Fire_red.tile in
  let title = Option.value title ~default:"FireRed" in
  let ended = ref 0 in
  let played =
    S.play ~start react (fun () ->
        let titles =
          [ { Running_game.name = title; shows = (fun _ -> true) } ]
        in
        let steps =
          Running_game.live_game_steps ~log:ignore ~picture ~tile titles
        in
        let r = Running_game.check steps ~name:"FireRed" in
        ended := int_of_float (Effects.now ());
        match r with Ok () -> "ok" | Error e -> "error: " ^ e)
  in
  (played, !ended)

let plays expected (played, _) = assert_that played (is_text expected)

let test_live_from_home _ =
  let started = live S.Home_fire_red_last (live_console ()) in
  plays "ok; X, B, A; ends on game" started;
  plays "ok; B, X, B, A; ends on game" (live S.Home_dimmed (live_console ()));
  plays "ok; X, X, B, A; ends on game"
    (live S.Home_fire_red_last (live_console ~xs_lost:1 ()))

let test_live_refused_on_home _ =
  plays
    ("error: "
   ^ "HOME's cursor is on LeafGreen, not FireRed: start FireRed (its save at \
      the checkpoint's start) and run again; no press; ends on HOME (FireRed \
      last)")
    (live ~title:"LeafGreen" S.Home_fire_red_last (live_console ()));
  plays
    "error: no game is open on HOME: start FireRed (its save at the \
     checkpoint's start) and run again; X, X; ends on HOME (FireRed last)"
    (live S.Home_fire_red_last (live_console ~is_open:false ()));
  plays
    "error: HOME's \"Close software?\" popup did not go away after B; X, B; \
     ends on the close popup"
    (live S.Home_fire_red_last (live_console ~b_lost:true ()))

let test_live_from_game _ =
  plays "ok; Home, X, B, A; ends on game" (live S.Game (live_console ()));
  plays
    "error: HOME's cursor is on LeafGreen, not FireRed: start FireRed (its \
     save at the checkpoint's start) and run again; Home; ends on HOME \
     (FireRed last)"
    (live ~title:"LeafGreen" S.Game (live_console ()))

(* The close question over HOME reads as no HOME, so the start looks like one in
   a game. HOME leaves it, with the cursor on whatever tile it was: no A there
   unless the run's game is open. *)
let test_live_from_a_popup _ =
  let from_popup ?title console = live ?title S.Close_popup console in
  plays "ok; Home, X, B, A; ends on game" (from_popup (live_console ()));
  plays
    "error: no game is open on HOME: start FireRed (its save at the \
     checkpoint's start) and run again; Home, X, X; ends on HOME (FireRed \
     last)"
    (from_popup (live_console ~is_open:false ()));
  plays
    "error: HOME's cursor is on LeafGreen, not FireRed: start FireRed (its \
     save at the checkpoint's start) and run again; Home; ends on HOME \
     (FireRed last)"
    (from_popup ~title:"LeafGreen" (live_console ~is_open:false ()));
  plays "error: the HOME menu did not show; Home, Home; ends on the close popup"
    (from_popup (live_console ~home_lost:true ()))

let test_live_from_a_dialog _ =
  plays
    "error: the online check is over HOME: close it and run again; no press; \
     ends on the online check"
    (live S.Online_check (live_console ()));
  plays
    "error: a system error is over HOME: close it and run again; no press; \
     ends on the system error"
    (live S.System_error (live_console ()))

(* The picture that goes away again after 0.3 s is not the game yet: the wait
   starts anew when it is back, 1 s after A. Without the flicker it starts when
   A's press is over, 0.5 s after A. *)
let test_live_picture_goes_away _ =
  let _, straight = live S.Home_fire_red_last (live_console ()) in
  let played, flickered =
    live S.Home_fire_red_last (live_console ~flicker:true ())
  in
  plays "ok; X, B, A; ends on game" (played, flickered);
  assert_that (flickered - straight) (equal_to ~printer:string_of_int 500)

let () =
  run_test_tt_main
    ("Switch.Running_game"
    >::: [
           "the run's game: into it once" >:: test_runs_game;
           "another game's title: refused, on HOME" >:: test_other_title;
           "no known title: refused, on HOME" >:: test_no_known_title;
           "no game open: refused, nothing launched" >:: test_none_open;
           "the popup stays: refused" >:: test_popup_stays;
           "HOME not reached: its error, nothing read" >:: test_home_not_reached;
           "not back in the game: the resume's error" >:: test_not_back;
           "live from HOME: lit, X asks, B leaves, A once"
           >:: test_live_from_home;
           "live from HOME: refused without A" >:: test_live_refused_on_home;
           "live from a game: HOME, then as from HOME" >:: test_live_from_game;
           "live from a popup over HOME: no A unless the game is open"
           >:: test_live_from_a_popup;
           "live from a dialog over HOME: refused, no press"
           >:: test_live_from_a_dialog;
           "live from HOME: a picture that goes away is not the game yet"
           >:: test_live_picture_goes_away;
         ])
