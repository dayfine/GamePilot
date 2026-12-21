(** SV AutoStory's events that walk to someone and talk, as the fork plays its
    tutorial checkpoints (PokemonSV_AutoStoryTools.cpp), after the tutorial save
    ({!Sv_actions.Tutorial_save}, the game's [save]): a walk
    ({!Sv_rules.Walk_args}), for each leg the camera turned to a heading
    ({!Camera_turn}) and the stick up for a time, 400 ms released, then forward
    until a dialog box (20 s at most, {!Story_walk.until_dialog}); A mashed
    until the overworld (360 s at most); the main menu opened, where the fork
    ends each checkpoint. A plan writes them as a [walk], a
    [mash_until_overworld] (or the engine's [talk]) and an [open_menu] event;
    each event's [name] (its id) starts its log and failure lines
    (["SV <name>: "]). *)

type screen = Walk_and_talk_steps.screen
(** What the checkpoint reads on screen ({!Walk_and_talk_steps.screen}). *)

val nothing : screen
(** No screen read. *)

type game_steps = Walk_and_talk_steps.game_steps
(** What the checkpoint reads and does in the game
    ({!Walk_and_talk_steps.game_steps}). *)

val walk :
  game_steps ->
  name:string ->
  from:Travel_change.tracked ->
  ends_on_foot:bool ->
  Sv_rules.Walk_args.t ->
  (Travel_change.tracked, Engine_run.Failure.cause) result
(** The walk from [from]: its [by], [recenter], path and end; returns how the
    player travels after (on foot through a door, or with [ends_on_foot] unless
    it ends in a battle). Routes, ride legs and [wild_move] timed sticks fight
    wild battles. Fails as [mount_refused], [walk_failed], [leg_interrupted]. *)

val dismount :
  game_steps -> name:string -> (unit, Engine_run.Failure.cause) result
(** {!Travel_change.dismount}: get off Koraidon or Miraidon, for a plan's
    [dismount] event; done with no Plus when a dialog box shows instead of the
    main menu. *)

val mash_until_overworld :
  ?limit_ms:int ->
  game_steps ->
  name:string ->
  button:Sv_rules.Action.button ->
  b_after_a:bool ->
  stop_on_overworld:bool ->
  (unit, Engine_run.Failure.cause) result
(** [button] mashed until the overworld ([overworld_failed] after 360 s), with B
    after each 2 s when [b_after_a] ({!Story_walk.mash_until_overworld}): a talk
    that ends facing someone A would talk to again. When [stop_on_overworld] is
    [true], races the mash batch and cancels on the first overworld frame
    without dialog. *)

val mash_until_prompt :
  game_steps ->
  name:string ->
  answers:int list ->
  settle_ms:int ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** A plan's [mash_until_prompt] ({!Mash_until_prompt.run_in_checkpoint}): A on
    each finished dialog line until a choice prompt settles, optionally
    answering each prompt in [answers] by cursor offset and an A mash. *)

val talk_refusing_choice :
  game_steps ->
  name:string ->
  wait_for_talk:bool ->
  pass_on_no_talk:bool ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** A plan's [talk_refusing_choice] ({!Talk_refusing_choice.run}): a talk
    cleared with A to the overworld; a Yes/No or a talk's menu fails with
    [choice_refused], an A that starts no talk with [no_talk] unless
    [pass_on_no_talk]. *)

val talk : game_steps -> name:string -> (unit, Engine_run.Failure.cause) result
(** A plan's built-in [talk] ({!Story_walk.talk}): A to whoever the player faces
    until a dialog box shows ([talk_failed] after 5 presses), then A mashed
    until the overworld, stopping on its first frame so a last A does not talk
    again ([overworld_failed] after 360 s). *)

val seek_landmark :
  game_steps ->
  name:string ->
  Camera_aim.landmark ->
  (unit, Engine_run.Failure.cause) result
(** A plan's ["seek_camera"]: stand, turn the camera until the landmark shows,
    and align on it ({!Flee_reaim.seek}). *)

val press_button :
  game_steps ->
  button:Sv_rules.Action.button ->
  count:int ->
  wait_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Press [button] [count] times with [wait_ms] cooldown after each press. *)

val mash_button :
  game_steps ->
  button:Sv_rules.Action.button ->
  duration_ms:int ->
  wait_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Mash [button] for [duration_ms], then wait [wait_ms]. *)

val ensure_overworld :
  game_steps -> name:string -> (unit, Engine_run.Failure.cause) result
(** Waits briefly for the overworld with no menu, map or dialogue, without
    sending controller input. *)

val open_menu :
  game_steps -> name:string -> (unit, Engine_run.Failure.cause) result
(** {!Overworld_menu.open_menu}: X, and X again whenever the overworld shows,
    until the main menu. *)

val menu_steps :
  ?no_dialog:bool -> game_steps -> name:string -> Overworld_menu.game_steps
(** {!Walk_and_talk_steps.menu_steps}. *)

val battle_steps : game_steps -> name:string -> Walk_wild_battle.game_steps
(** {!Walk_and_talk_steps.battle_steps}. *)

val face_heading :
  game_steps ->
  name:string ->
  heading_deg:float ->
  (unit, Engine_run.Failure.cause) result
(** {!Walk_and_talk_steps.face_heading}. *)

val camera_heading :
  game_steps ->
  name:string ->
  fallback_deg:float ->
  (float, Engine_run.Failure.cause) result
(** The camera's compass heading, read once from the minimap's N with no turn;
    an N that does not read turns the camera to [fallback_deg] and gives it. *)
