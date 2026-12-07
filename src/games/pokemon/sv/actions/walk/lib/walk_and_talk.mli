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

type screen = {
  menu_open : bool;
      (** {!Sv_readers.Main_menu.cursor} or {!Sv_readers.Menu_highlight.shown}.
      *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
  map_region : Sv_readers.Map_region.t option;
      (** {!Sv_readers.Map_region.read}, while a fly holds its probes. *)
  place_menu : Sv_readers.Map_place_menu.t;
      (** {!Sv_readers.Map_place_menu.read}, while a fly holds its probes. *)
  north : float option;  (** {!Sv_readers.Radar_north.read}: the N's angle. *)
}
(** What the checkpoint reads on screen. *)

val nothing : screen
(** No screen read. *)

type game_steps = {
  read_screen : unit -> screen;
  read_position :
    map:string ->
    last:Stick_walk.Map_leg.point option ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
      (** Read the player's north-up minimap position on [map] near [last]
          ({!Map_walk.game_steps}), for waypoint routes. *)
  read_map_position :
    map:string ->
    around:Sv_readers.Minimap_position.point * float ->
    Sv_readers.Minimap_position.match_result option;
      (** {!Sv_readers.Map_position.read_match} against [map] on the latest
          frame, while the map is open ({!Map_check}). *)
  read_north_by_map : unit -> float option;
      (** The N's angle for a camera turn whose N is hidden: the radar's if it
          reads now, else the minimap matched against the last route's map near
          its last position. *)
  read_battle_slot : unit -> int option;
      (** {!Sv_readers.Battle_menu.read} when resolving a non-overworld
          interrupt during a waypoint route. *)
  read_move_slot : unit -> int option;
      (** {!Sv_readers.Battle_move_menu.read}, while fighting a wild battle
          ({!Walk_wild_battle}). *)
  level_up : Pokemon_battle.Level_up.game_steps;
      (** After a wild win ({!After_wild_win}): evolutions let run, moves
          declined ({!Sv_actions.Live_battle_level_up}). *)
  read_pokecenter_icons : unit -> Sv_readers.Map_pokecenter_icons.icon list;
      (** {!Sv_readers.Map_pokecenter_icons.read} on a fresh frame, while a fly
          puts the map's cursor on a Pokémon Center ({!Overworld_menu.fly}). *)
  submit : Wire.command list -> unit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
      (** Run a batch of commands via {!Effects.race}, stopping on the first
          frame matching [stop]; returns [true] if stopped, [false] if the batch
          completed. *)
  now : unit -> float;
  log : string -> unit;
}
(** What the checkpoint reads and does in the game. *)

val walk :
  game_steps ->
  name:string ->
  from:Sv_rules.Walk_args.travel ->
  ends_on_foot:bool ->
  Sv_rules.Walk_args.t ->
  (Sv_rules.Walk_args.travel, Engine_run.Failure.cause) result
(** Get from [from], how the player travels now, into the walk's [by]
    ({!Travel_change.change}: Plus, or nothing when already there), press L once
    when the walk [recenter]s ({!Camera_turn.recenter}), play the walk's legs,
    route or sticks, then its end, and return how the player travels after it:
    on foot through a door (the game allows no ride indoors), else the walk's
    [by]. With [ends_on_foot] (the checkpoint's last walk), a ride is left at
    the end. A walk that ends in a battle ({!Battle_start}) presses nothing
    after it, [ends_on_foot] or not, returns its [by], and fights no wild battle
    on its route. Each leg after the first is skipped when the talk has already
    started (a dialog box, or no overworld); the walk to the dialog is not
    ([walk_failed] after 20 s).

    A mount the game refuses fails the walk with [mount_refused], the walk's
    name in its message ({!Travel_change}). *)

val dismount :
  game_steps -> name:string -> (unit, Engine_run.Failure.cause) result
(** {!Travel_change.dismount}: get off Koraidon or Miraidon, for a plan's
    [dismount] event. *)

val mash_until_overworld :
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

val talk : game_steps -> name:string -> (unit, Engine_run.Failure.cause) result
(** A plan's built-in [talk] ({!Story_walk.talk}): A to whoever the player faces
    until a dialog box shows ([talk_failed] after 5 presses), then A mashed
    until the overworld, stopping on its first frame so a last A does not talk
    again ([overworld_failed] after 360 s). *)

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
(** The menu steps of an event named [name] ({!Overworld_menu}), as its
    [open_menu] and [ensure_overworld] use them and a fly
    ({!Overworld_menu.fly}) does: the overworld read only with no dialog box
    when [no_dialog] (default false). *)

val battle_steps : game_steps -> name:string -> Walk_wild_battle.game_steps
(** The reads and presses {!Walk_wild_battle} needs, from a walk's [game_steps];
    its failures and log lines are named [name]. *)

val face_heading :
  game_steps ->
  name:string ->
  heading_deg:float ->
  (unit, Engine_run.Failure.cause) result
(** {!Camera_turn.face}: turn the camera to a compass heading. *)
