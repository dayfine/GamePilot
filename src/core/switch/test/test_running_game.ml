(* Which game runs, read on HOME (Running_game.check), on fake game steps:
   HOME, the title over the cursor's tile, back to the game. The run's game
   passes; another game's title, or none known, fails naming what was read
   (console A, 2026-12-05: a Violet run played Scarlet's save). Back to the
   game either way, so a refused run leaves the console as it found it; a
   failed HOME reads nothing. *)

open Switch
open OUnit2
open Matchers

type outcome = {
  result : (unit, string) result;
  steps : string list;
  logged : string list;
}

let checked ?(home = Ok ()) ?(back = Ok ()) running =
  let steps = ref [] and lines = ref [] in
  let step s = steps := s :: !steps in
  let game_steps : Running_game.game_steps =
    {
      go_home =
        (fun () ->
          step "home";
          home);
      running_title =
        (fun () ->
          step "read";
          running);
      back_to_game =
        (fun () ->
          step "back";
          back);
      log = (fun l -> lines := l :: !lines);
    }
  in
  let result = Running_game.check game_steps ~name:"Pokémon Violet" in
  { result; steps = List.rev !steps; logged = List.rev !lines }

let is_result =
  equal_to ~printer:(function Ok () -> "Ok ()" | Error e -> "Error " ^ e)

let is_strings = equal_to ~printer:(String.concat "; ")
let all_steps = [ "home"; "read"; "back" ]

let scarlet_runs =
  "the console runs Pokémon Scarlet, not Pokémon Violet: start Pokémon Violet \
   (its save at the checkpoint's start) and run again"

let none_known =
  "no known game's title shows over the running game's tile on HOME: cannot \
   tell that the console runs Pokémon Violet"

let not_back = "the game did not show after A on HOME"

let test_runs_game _ =
  let o = checked (Some "Pokémon Violet") in
  assert_that o.result (is_result (Ok ()));
  assert_that o.steps (is_strings all_steps);
  assert_that o.logged (is_strings [ "[Game] Pokémon Violet runs." ])

let test_other_game _ =
  let o = checked (Some "Pokémon Scarlet") in
  assert_that o.result (is_result (Error scarlet_runs));
  assert_that o.steps (is_strings all_steps);
  assert_that o.logged (is_strings [ "[Game] " ^ scarlet_runs ])

let test_no_known_title _ =
  assert_that (checked None).result (is_result (Error none_known))

let test_home_not_reached _ =
  let o = checked ~home:(Error "the HOME menu did not show") None in
  assert_that o.result (is_result (Error "the HOME menu did not show"));
  assert_that o.steps (is_strings [ "home" ])

let test_not_back _ =
  assert_that (checked ~back:(Error not_back) (Some "Pokémon Violet")).result
    (is_result (Error not_back));
  assert_that (checked ~back:(Error not_back) (Some "Pokémon Scarlet")).result
    (is_result (Error (scarlet_runs ^ "; back to the game: " ^ not_back)))

let () =
  run_test_tt_main
    ("Switch.Running_game"
    >::: [
           "the run's game: ok, HOME, read, back, logged" >:: test_runs_game;
           "another game: refused naming it, back all the same"
           >:: test_other_game;
           "no known title: refused" >:: test_no_known_title;
           "HOME not reached: its error, nothing read" >:: test_home_not_reached;
           "not back in the game: the resume's error" >:: test_not_back;
         ])
