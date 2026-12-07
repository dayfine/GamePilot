module Walk = Swsh_actions.Screen_walk

let battle_timeout_ms = 300_000
let ball_menu_ms = 1500
let release_ms = 300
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

(* X on the battle menu opens the last ball used; A throws it. *)
let throw_ball (mash_steps : Mash_control.game_steps) () =
  let inp : Mash_control.screen Switch.Menu_input.game_steps =
    {
      read_screen = mash_steps.read_screen;
      submit = mash_steps.submit;
      now = mash_steps.now;
    }
  in
  Switch.Menu_input.press inp Wire.X ball_menu_ms;
  Switch.Menu_input.press inp Wire.A release_ms;
  Ok ()

let action (mash_steps : Mash_control.game_steps) event args =
  let win_battle () =
    Mash_control.mash_until_overworld mash_steps ~b_after_a:false
      ~timeout_ms:battle_timeout_ms
  in
  Grass_battles.action
    {
      sweep = sweep mash_steps;
      throw_ball = throw_ball mash_steps;
      win_battle;
      log = mash_steps.log;
    }
    event args
