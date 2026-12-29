(** The steps {!Walk_and_talk}'s events give the modules they play
    ({!Overworld_menu}, {!Story_walk}, {!Travel_change}, {!Camera_turn},
    {!Walk_wild_battle}, {!Map_walk}, {!Timed_hold}, {!Walk_end}), built from
    one event's reads and presses; each event's [name] starts their log and
    failure lines (["SV <name>: "]). *)

type screen = {
  menu_open : bool;
      (** {!Sv_readers.Main_menu.cursor} or {!Sv_readers.Menu_highlight.shown}.
      *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  grey_box : bool;
      (** {!Sv_readers.Dialog_box.grey_box}: a person's light grey box, which a
          fade to black never reads as. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  yes_no : bool;
      (** {!Sv_readers.Yes_no.read} other than [Not_shown]: a Yes/No choice. *)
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

type raced_frame = {
  screen : screen;
  measured : Effects.measurements;  (** All that was read of it. *)
  battle_slot : int option;  (** {!Sv_readers.Battle_menu.read}. *)
}
(** A frame of {!game_steps}' [race_battle] and [race_dodging]. *)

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
  read_next_pokemon_prompt : unit -> int option;
      (** {!Sv_readers.Next_pokemon_prompt.read} on a fresh frame, on a wild
          battle's screen no other reader knows for 5 s ({!Wild_flee}). *)
  level_up : Pokemon_battle.Level_up.game_steps;
      (** After a wild win ({!After_wild_win}): evolutions let run, moves
          declined ({!Sv_actions.Live_battle_level_up}). *)
  read_pokecenter_icons : unit -> Sv_readers.Map_pokecenter_icons.icon list;
      (** {!Sv_readers.Map_pokecenter_icons.read} on a fresh frame, while a fly
          puts the map's cursor on a Pokémon Center ({!Overworld_menu.fly}). *)
  read_fast_travel_icons : unit -> Sv_readers.Map_fast_travel_icons.icon list;
      (** The fast-travel icons away from the Centers on a fresh frame
          ({!Sv_readers.Map_fast_travel_icons}), while a fly to a fast-travel
          place puts the map's cursor on one. *)
  read_map_window : unit -> Sv_readers.Gray_pgm.t option;
      (** {!Sv_readers.Map_shift.read} on a fresh frame, while a fly moves the
          map's cursor ({!Map_pan}). *)
  read_ride : unit -> Sv_readers.Ride_indicator.t option;
      (** {!Sv_readers.Ride_indicator.read} on a fresh frame that shows the main
          menu too, for a travel change ({!Travel_change}). *)
  read_orthworm : unit -> bool;
      (** {!Sv_readers.Orthworm_in_sight.shown} on a fresh frame, for a walk's
          ["end": "orthworm_in_sight"]. *)
  read_gym_icon : unit -> Sv_readers.Minimap_gym_icon.icon option;
      (** {!Sv_readers.Minimap_gym_icon.read} on a fresh frame, for a walk's
          ["end": "gym_icon_door"]. *)
  read_objective_marker : unit -> Sv_readers.Minimap_gym_icon.icon option;
      (** {!Sv_readers.Minimap_objective_marker.read} on a fresh frame, for a
          walk's ["end": "objective_marker_shown"] or ["objective_marker_near"].
      *)
  read_wild_ball : unit -> bool;
      (** {!Sv_readers.Wild_ball_button.shown} on a fresh frame. *)
  read_talk_menu : unit -> bool;
      (** {!Sv_readers.Talk_menu.on_top_row} on a fresh frame: a talk's menu at
          the right with its cursor on the top row, for a
          [talk_refusing_choice]. *)
  move_to_lead_card : unit -> (unit, string) result;
      (** {!Sv_actions.Main_menu_cursor.to_lead_card}, while the lead is Auto
          Healed after a wild battle it fainted in, on a walk that fights
          ({!Lead_auto_heal}). *)
  read_lead_fainted : unit -> bool option;
      (** {!Sv_readers.Main_menu.party_fainted} of the lead's card on a fresh
          frame, after that Auto Heal. *)
  last_flee : unit -> float option;
      (** When a walk of this checkpoint run last ran from a wild battle, on
          [now]'s clock ({!Wild_battle_policy}); [None] before the first. *)
  record_flee : float -> unit;  (** Keeps that time for [last_flee]. *)
  minimap_unlocked : unit -> bool;
      (** Whether a camera turn of this checkpoint run has proved the minimap
          unlocked ({!Camera_turn.game_steps}); [false] before. *)
  record_minimap_unlocked : unit -> unit;
      (** Keeps that proof for [minimap_unlocked]. *)
  delays : Sv_motion.Loop_delays.t;
      (** How late this setup's loop is, for the walks that dodge. *)
  submit : Wire.command list -> unit;
  queue : Wire.command list -> unit;
      (** {!Effects.queue}: returns once the daemon took the commands. *)
  wait_until : float -> unit;
      (** Returns at daemon time [t_ms]: the first frame at or past it. *)
  race : Wire.command list -> stop:(screen -> bool) -> bool;
      (** Run a batch of commands via {!Effects.race}, stopping on the first
          frame matching [stop]; returns [true] if stopped, [false] if the batch
          completed. *)
  race_battle : Wire.command list -> stop:(raced_frame -> bool) -> bool;
      (** [race] with {!Sv_readers.Battle_menu}'s probes held for the batch, so
          [stop] sees each frame's battle menu and time: only timed sticks with
          a [wild_move] or a [wild] that do not dodge ({!Timed_sticks}). *)
  race_dodging :
    Wire.command list ->
    walk:Sv_dodging.Frame_listener.walk ->
    probes:Wire.probe_spec list ->
    started:(float -> unit) ->
    stop:(raced_frame -> Sv_avoid.Seen_on_run.t -> bool) ->
    keep:(unit -> bool) option ->
    bool;
      (** [race_battle] that also looks for wild Pokémon and the ground ahead,
          and at [probes]. [walk] sends it, for the listeners. [started] gets
          the daemon time the batch goes out; [keep] as
          {!Sv_dodging.Dodge_sticks.game_steps}' [race]. *)
  with_way :
    route:string ->
    (Sv_dodging.Way_source.t ->
    estimate:Sv_place.Walk_estimate.t ref ->
    Sv_dodging.Way_source.stretch ->
    (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result;
      (** Runs a walk with this route's {!Sv_dodging.Way_source}, the walk's
          estimate, begun where the route begins, and the first stretch, what
          leads it read meanwhile. Fails for a route that was not read before
          the run, and for a walk that ended before the route's end. *)
  race_corridor :
    Wire.command list ->
    stop:(screen -> Sv_readers.Minimap_corridor.t option -> bool) ->
    bool;
      (** [race] with {!Sv_readers.Minimap_corridor}'s probes held for the
          batch, so [stop] sees each frame's corridor read: only the legs of a
          walk with a ["stay_centred"] race it ({!Centre_watch}). *)
  on_land : map:string -> Stick_walk.Map_leg.point -> bool option;
      (** Whether [map]'s reference shows land at the point
          ({!Sv_readers.Map_ground}); [None] off the map or with no map. A
          steady stretch takes no read in the sea ({!Steady_ride}). *)
  now : unit -> float;
  log : string -> unit;
}
(** What the checkpoint reads and does in the game. *)

val log : game_steps -> name:string -> string -> unit
(** [log steps ~name line]: [line] logged as ["SV <name>: <line>"]. *)

val race_story :
  game_steps -> Wire.command list -> stop:(Story_walk.screen -> bool) -> bool
(** [race] stopping on a {!Story_walk.screen}. *)

val menu_steps :
  ?no_dialog:bool -> game_steps -> name:string -> Overworld_menu.game_steps
(** The menu steps of an event named [name] ({!Overworld_menu}), as its
    [open_menu] and [ensure_overworld] use them and a fly
    ({!Overworld_menu.fly}) does: the overworld read only with no dialog box
    when [no_dialog] (default false). *)

val walk_steps : game_steps -> name:string -> Story_walk.game_steps
(** The steps of a talk or a mash until the overworld ({!Story_walk}). *)

val travel_steps : game_steps -> name:string -> Travel_change.game_steps
(** The steps of a change of travel ({!Travel_change}). *)

val turn_steps : game_steps -> name:string -> Camera_turn.game_steps
(** The steps of a camera turn ({!Camera_turn}). *)

val read_camera_heading : game_steps -> unit -> float option
(** The camera's compass heading from the minimap's N; [None] when unread. *)

val face_heading :
  game_steps ->
  name:string ->
  heading_deg:float ->
  (unit, Engine_run.Failure.cause) result
(** {!Camera_turn.face}: turn the camera to a compass heading. *)

val battle_steps : game_steps -> name:string -> Walk_wild_battle.game_steps
(** The reads and presses {!Walk_wild_battle} needs, from a walk's [game_steps];
    its failures and log lines are named [name]. *)

val rider :
  game_steps ->
  map:string ->
  by:Sv_rules.Walk_args.travel ->
  dash_from_px:float option ->
  Steer_ride.rider option
(** A ride's steered route on [map] ({!Steered_route}); [None] on foot. *)

val map_walk_steps :
  game_steps ->
  name:string ->
  map:string ->
  by:Sv_rules.Walk_args.travel ->
  dash_from_px:float option ->
  expect_talk:bool ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  Map_walk.game_steps
(** The steps of a waypoint route on [map] ({!Map_walk}): wild battles met as
    [wild] says on the way, none when the walk ends in a battle
    ({!Battle_start}). *)

val retry_on_wild_battle :
  game_steps ->
  name:string ->
  wild:Sv_rules.Walk_args.wild ->
  (unit -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** {!Walk_wild_battle.retry_over_battle}, over at most 3 wild battles. *)

val hold_steps :
  game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  face_heading:(unit -> (unit, Engine_run.Failure.cause) result) ->
  Timed_hold.game_steps
(** The steps of a mounted timed hold ({!Timed_hold.hold}). *)

val timed_sticks_steps :
  game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  Timed_sticks.game_steps
(** The steps of timed sticks raced against a wild battle's action menu
    ({!Timed_sticks.play}): wild battles met as [wild] says. *)

val end_steps :
  game_steps ->
  name:string ->
  wild:Sv_rules.Walk_args.wild ->
  Walk_end.game_steps
(** The steps of a walk's end ({!Walk_end.finish}). *)
