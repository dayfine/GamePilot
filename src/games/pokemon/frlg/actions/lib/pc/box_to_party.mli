(** Withdraws box Pokémon into the party by MOVE POKéMON: boxes numbered from
    Box 1's Stars wallpaper, walked from a named box (else Box 1), only occupied
    slots visited, and never a Pokémon in its own living-dex slot unless
    allowed; or, slots named, the hand taken straight to each, its species
    checked, and nothing walked. GamePilot's own, not a port: the fork has no
    withdraw, and {!Pc_withdraw} walks WITHDRAW POKéMON's every slot from the
    PC's box. *)

type game_steps = {
  move : Move_pokemon.game_steps;  (** The box screen and its menus. *)
  read_grid : unit -> bool list option;
      (** With the hand on the box title, the 30 slots that hold a Pokémon,
          row-major ({!Frlg_readers.Pc_box_occupancy.occupied}). *)
  holds_item : unit -> bool option;
      (** PKMN DATA's held-item line has text
          ({!Frlg_readers.Pc_box_screen.holds_item}). *)
}
(** What {!run} reads and does in the game. *)

val screen_game_steps : log:(string -> unit) -> game_steps
(** Live game steps over MOVE POKéMON's box screen. *)

val settled_grid : game_steps -> bool list option
(** {!game_steps.read_grid} once two reads in a row agree; [None] when they do
    not in a few. *)

type request = {
  picks : Pc_withdraw_steps.pick list;
      (** One Pokémon each, as {!Pc_withdraw_steps} takes them. *)
  box : int option;  (** The box (1..14) to walk first; [None]: Box 1. *)
  from_living_dex : bool;
      (** A Pokémon in its own living-dex slot may be taken too. *)
  living_dex_slot : string -> Living_dex_plan.slot option;
      (** A species' living-dex slot. *)
  slots : Living_dex_plan.slot list;
      (** The slot of each pick, in order: each taken from there, PKMN DATA
          checked first ({!Pc_withdraw_args}' ["from"]); [box] and
          [from_living_dex] unread. [[]]: the boxes walked. *)
}
(** What to withdraw, and from where. *)

val run :
  log:(string -> unit) ->
  game_steps ->
  request ->
  (string list, Pokemon_engine.Failure.cause) result
(** One Pokémon per pick into the party, the PC closed after: the species taken.
    Fails, nothing held, as [box_one_unread], [party_full], [no_withdraw_match],
    [withdraw_slot_mismatch] (a named slot not as asked, left untouched) or
    {!Move_pokemon}'s causes. *)

val withdraw :
  log:(string -> unit) ->
  Pc_withdraw_args.t ->
  (string list, Pokemon_engine.Failure.cause) result
(** [pc_withdraw] on the game: {!run} with the save's living-dex slots; on a
    save whose boxes show no Stars wallpaper (no Box 1 to number them from, so
    no living dex) and no box or slots named, falls back to {!Pc_withdraw}'s
    WITHDRAW POKéMON walk. *)
