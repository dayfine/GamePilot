(** On the map, the fly to the flypoint under the cursor, as the fork's fly from
    the map with its check for the "Fly here" row
    (PokemonSV_WorldNavigation.cpp): {!Overworld_menu.fly} and
    {!Overworld_menu.fly_here} end with it. *)

type screen = {
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
  place_menu : Sv_readers.Map_place_menu.t;
      (** {!Sv_readers.Map_place_menu.read}: the menu A opens at the cursor. *)
}
(** What the fly reads. *)

type game_steps = {
  read_screen : unit -> screen;
  snap_to_flypoint : unit -> (unit, Engine_run.Failure.cause) result;
      (** The cursor put on the nearest icon of the fly's flypoint kind
          ({!Pokecenter_snap.run}): a Pokémon Center's, or a fast-travel icon's.
      *)
  submit : Wire.command list -> unit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
  log : string -> unit;
}
(** What the fly reads and does in the game. *)

val fly :
  game_steps -> snap_again:bool -> (unit, Engine_run.Failure.cause) result
(** From the map, flies to the flypoint at the cursor (as the fork's fly in
    PokemonSV_WorldNavigation.cpp); with [snap_again], a menu with no "Fly here"
    is closed, the cursor snapped onto the nearest flypoint icon and the menu
    opened once more. Any failure is [fly_failed]. *)
