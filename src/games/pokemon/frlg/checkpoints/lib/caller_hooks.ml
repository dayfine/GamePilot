open Pokemon_engine

(* Told here and not at the runner's Passed: a branch's events are reported
   under the branch's own index, and a save that worked counts even when its
   declared place then does not hold. egg_rng's own save at the Day Care is
   made inside its action, so it is not told. *)
let telling_saves on_saved (game : Game.t) =
  let told outcome =
    if Result.is_ok outcome then on_saved (game.position ());
    outcome
  in
  let run_builtin (event : Plan.event) =
    let outcome = game.run_builtin event in
    match event.kind with Save -> told outcome | _ -> outcome
  in
  let telling = function
    | "save_game", save ->
        ("save_game", fun event args -> told (save event args))
    | action -> action
  in
  { game with run_builtin; game_actions = List.map telling game.game_actions }

let telling_flags on_flag_held (game : Game.t) =
  let flag_holds flag =
    let held = game.flag_holds flag in
    if held then on_flag_held flag;
    held
  in
  { game with flag_holds }

let add ?on_saved ?on_flag_held ~actions (game : Game.t) =
  Option.fold ~none:game ~some:(fun f -> telling_saves f game) on_saved
  |> fun game ->
  Option.fold ~none:game ~some:(fun f -> telling_flags f game) on_flag_held
  |> fun game -> { game with game_actions = actions @ game.game_actions }
