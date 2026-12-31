(** A fly's last step on the map: the cursor put on the nearest Pokémon Center
    icon, or fast-travel icon ({!Sv_readers.Map_fast_travel_icons}), as the
    fork's fly (Programs/PokemonSV_WorldNavigation.cpp) moves its cursor onto
    the nearest icon it detects, zooming out to find one it cannot see. Where it
    differs: it moves in the fly route's pulses, reading after each, and takes
    an icon only within a reach that grows with the fly's move, so a short fly
    gone astray does not take another town's Center. *)

type game_steps = {
  read_pokecenter_icons :
    unit -> Sv_readers.Map_pokecenter_icons.icon list option;
      (** {!Sv_readers.Map_pokecenter_icons.read} on a fresh frame of the map;
          [None] when the map closed. *)
  read_fast_travel_icons :
    unit -> Sv_readers.Map_fast_travel_icons.icon list option;
      (** The fast-travel icons' read, as {!Overworld_menu.game_steps}'. *)
  move : Sv_rules.Fly_route.pulse list -> unit;
      (** The stick pulses, the map settled after the last. *)
  zoom : Sv_rules.Action.map_zoom -> unit;
      (** ZL or ZR: the map zoomed out or in one step, settled. *)
  log : string -> unit;
}
(** What the snap reads and does in the game. *)

(** Whether the snap finished on the map or stopped because the map closed. *)
type outcome =
  | Done
      (** Snapped onto an icon, found none within reach, or spent its moves. *)
  | Map_closed  (** The map closed before the icons were read. *)

type offset = { east : float; north : float }
(** An icon's place from the cursor, map px at default zoom. *)

type limits = {
  reach_px : float;
      (** 120: the reach of a short move (a 175 px fly's pulses have ended up to
          64 px off its target). *)
  reach_share : float;
      (** 0.25: a longer move's reach is this share of it (1000 to 1430 px flies
          have ended up to 156 px off, a tenth). *)
  on_icon_px : float;
      (** 5: an axis this close needs no move; the icon is 12 px across. *)
  moves : int;  (** 5 moves at most. *)
  zoomed_out_scale : float;
      (** 2.4: one zoom step out shows the map this many times smaller around
          the cursor. *)
}
(** How near an icon is taken and how long the snap tries. *)

val limits : limits
(** The snap's limits. *)

val reach : move_px:float -> float
(** How far from the cursor an icon is taken after a move of [move_px] map px:
    [reach_share] of it, [reach_px] at least. *)

val nearest :
  reach:float -> Sv_readers.Map_pokecenter_icons.icon list -> offset option
(** The offset of the icon nearest the cursor, when within [reach]. *)

val nearest_zoomed_out :
  reach:float -> Sv_readers.Map_pokecenter_icons.icon list -> offset option
(** {!nearest} on icons read with the map zoomed out one step, the offset at the
    default zoom ([zoomed_out_scale] times the frame's). *)

val run :
  game_steps -> flypoint:Sv_rules.Fly_route.flypoint -> move_px:float -> outcome
(** After a move of [move_px] map px, for a Center's or a fast-travel icon as
    [flypoint] says: reads, moves and reads again until the cursor is on the
    nearest icon within reach, there is none, the moves are spent, or the map
    closes; with none at the first read, looks once zoomed out. *)
