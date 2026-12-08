(** A fly's last step on the map: the cursor put on the nearest Pokémon Center
    icon, as the fork's fly to a Pokémon Center
    (Programs/PokemonSV_WorldNavigation.cpp) moves its cursor onto the nearest
    icon it detects.

    The icons are read ({!Sv_readers.Map_pokecenter_icons}); the one nearest the
    cursor, which stays at the frame's centre while the map moves under it, is
    taken when within {!limits}' reach. While it is more than {!limits}'
    [on_icon_px] off along an axis, the cursor moves that far in
    {!Sv_rules.Fly_route.pulses} (a map px is 3 px of the 1080p frame) and the
    icons are read again, at most {!limits}' [moves] moves. No icon within reach
    leaves the cursor where it is.

    Where it differs: the fork reads once and moves once, the stick pushed
    toward the icon for a time scaled from its distance, and its caller retries
    the whole fly with other scales; this moves in the fly route's measured
    pulses and reads after each move. *)

type game_steps = {
  read_icons : unit -> Sv_readers.Map_pokecenter_icons.icon list;
      (** {!Sv_readers.Map_pokecenter_icons.read} on a fresh frame of the map.
      *)
  move : Sv_rules.Fly_route.pulse list -> unit;
      (** The stick pulses, the map settled after the last. *)
  log : string -> unit;
}
(** What the snap reads and does in the game. *)

type offset = { east : float; north : float }
(** An icon's place from the cursor, map px at default zoom. *)

type limits = {
  reach_px : float;
      (** 120: an icon farther is not taken (a long fly's pulses have ended up
          to 80 px off its target: Levincia to Artazon, 2026-12-07). *)
  on_icon_px : float;
      (** 5: an axis this close needs no move; the icon is 12 px across. *)
  moves : int;  (** 5 moves at most. *)
}
(** How near an icon is taken and how long the snap tries. *)

val limits : limits
(** The snap's limits. *)

val nearest : Sv_readers.Map_pokecenter_icons.icon list -> offset option
(** The offset of the icon nearest the cursor, when within reach. *)

val run : game_steps -> unit
(** Reads, moves and reads again until the cursor is on the nearest icon, there
    is none within reach, or the moves are spent; each outcome logged. *)
