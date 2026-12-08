module Walk = Swsh_actions.Screen_walk

let battle_timeout_ms = 300_000
let max_balls = 8
let open_timeout_ms = 60_000

(* A stop is a battle only if the battle menu follows; a dialog or a stray
   fade gives control back first, and the legs go on. *)
let confirm_battle (mash_steps : Mash_control.game_steps) =
  match
    Mash_control.mash_until_battle mash_steps ~b_after_a:false
      ~timeout_ms:open_timeout_ms
  with
  | Ok () -> Ok true
  | Error { code = "battle_not_started"; _ } -> Ok false
  | Error _ as e -> e

let sweep mash_steps heading ms =
  match
    Switch.Stick_tilt.tilt ~degrees:heading ~duration_ms:ms ~release_ms:0 ()
  with
  | Error detail -> Error (Engine_run.Failure.cause "grass_sweep" detail)
  | Ok cmd -> (
      match
        Live_walk_screen.race_one cmd ~stop:(fun _ -> false) ~until_screen:true
      with
      | Walk.Stopped _ -> confirm_battle mash_steps
      | Walk.Finished -> Ok false)

(* Balls until the catch; out of balls, the battle goes on to a knock-out.
   B, not A, through what is left of the intro: an A that lands as the
   battle menu opens picks Fight. *)
let throw_balls (mash_steps : Mash_control.game_steps) () =
  let ( let* ) = Result.bind in
  let* () =
    Mash_control.mash_until_battle mash_steps ~b_after_a:true
      ~timeout_ms:open_timeout_ms
  in
  match
    Catch_pokemon.run mash_steps ~max_balls ~timeout_ms:battle_timeout_ms
  with
  | Error { code = "out_of_balls"; _ } -> Ok ()
  | result -> result

let action (mash_steps : Mash_control.game_steps) event args =
  let win_battle () =
    Mash_control.mash_until_overworld mash_steps ~b_after_a:false
      ~timeout_ms:battle_timeout_ms
  in
  Grass_battles.action
    {
      sweep = sweep mash_steps;
      throw_balls = throw_balls mash_steps;
      win_battle;
      log = mash_steps.log;
    }
    event args
