(* Which game runs, read on HOME (Running_game.check), on fake game steps:
   HOME, the title over the cursor's tile, back to the game. The run's game
   passes; another game's title, or none known, fails naming what was read
   (console A, 2026-12-05: a Violet run played Scarlet's save). Back to the
   game either way, so a refused run leaves the console as it found it; a
   failed HOME reads nothing. *)

open Switch

type outcome = { result : string; steps : string; logged : string }

let checked ?(home = Ok ()) ?(back = Ok ()) running part () =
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
  let result =
    match Running_game.check game_steps ~name:"Pokémon Violet" with
    | Ok () -> "ok"
    | Error e -> e
  in
  part
    {
      result;
      steps = String.concat " " (List.rev !steps);
      logged = String.concat " | " (List.rev !lines);
    }

let result o = o.result
let steps o = o.steps
let logged o = o.logged
let case name input expectation : Table_test.case = { name; input; expectation }

let scarlet_runs =
  "the console runs Pokémon Scarlet, not Pokémon Violet: start Pokémon Violet \
   (its save at the checkpoint's start) and run again"

let none_known =
  "no known game's title shows over the running game's tile on HOME: cannot \
   tell that the console runs Pokémon Violet"

let () =
  Table_test.run "running_game"
    [
      case "the run's game: ok" (checked (Some "Pokémon Violet") result) "ok";
      case "the run's game: HOME, read, back"
        (checked (Some "Pokémon Violet") steps)
        "home read back";
      case "the run's game: logged"
        (checked (Some "Pokémon Violet") logged)
        "[Game] Pokémon Violet runs.";
      case "another game: refused, naming it"
        (checked (Some "Pokémon Scarlet") result)
        scarlet_runs;
      case "another game: back to it all the same"
        (checked (Some "Pokémon Scarlet") steps)
        "home read back";
      case "another game: logged"
        (checked (Some "Pokémon Scarlet") logged)
        ("[Game] " ^ scarlet_runs);
      case "no known title: refused" (checked None result) none_known;
      case "HOME not reached: its error, nothing read"
        (checked ~home:(Error "the HOME menu did not show") None result)
        "the HOME menu did not show";
      case "HOME not reached: no read, no way back"
        (checked ~home:(Error "the HOME menu did not show") None steps)
        "home";
      case "the run's game, not back in it: the resume's error"
        (checked ~back:(Error "the game did not show after A on HOME")
           (Some "Pokémon Violet") result)
        "the game did not show after A on HOME";
      case "another game, not back in it: both errors"
        (checked ~back:(Error "the game did not show after A on HOME")
           (Some "Pokémon Scarlet") result)
        (scarlet_runs
       ^ "; back to the game: the game did not show after A on HOME");
    ]
