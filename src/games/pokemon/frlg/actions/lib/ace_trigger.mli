(** The ACE trigger (frlg.ace's 02-trigger,
    docs/design/frlg/FRLG-ACE-Execution.md): from the overworld facing a Pokémon
    Center's PC, MOVE POKéMON, a partner (any Pokémon) put in Box 3 slot 2 if
    that slot is empty, then the two swaps that run the box names' code, and a
    check that the game still answers. The presses follow pret pokefirered
    ([ce6406d]). New, not in the fork, which has no ACE. Box 3 is told by its
    title ({!Frlg_text.Box_title}), the code's name for it; the partner's
    species is never read: the swap needs a Pokémon there, not a given one. *)

type trigger = {
  box3_title : string;  (** Box 3's name: 0x0351 in slot 1. *)
  partner_box : int;
      (** Where the partner waits when Box 3 slot 2 is empty: its box (1-14,
          default 1) ... *)
  partner_slot : int option;
      (** ... and slot there (1-30); [None]: the box's first slot that holds a
          Pokémon (from slot 3 in Box 3), found on the box's grid read from one
          frame with the hand on the title. *)
}
(** ["ace_trigger"]'s args. *)

type game_steps = {
  open_move_pokemon : unit -> unit;
      (** From the overworld facing the PC to MOVE POKéMON's box screen, the
          hand on the shown box's first slot. *)
  press : Wire.button -> unit;  (** A press and the wait after it. *)
  read_title : string list -> string option;
      (** Which of these the box title reads, if any. *)
  slot_empty : unit -> bool option;
      (** PKMN DATA shows no text: the slot under the hand holds no Pokémon. *)
  read_grid : unit -> bool list option;
      (** With the hand on the title, which of the shown box's 30 slots hold a
          Pokémon, row-major, from one frame
          ({!Frlg_readers.Pc_box_occupancy.occupied}). *)
  ace_at_hand : unit -> bool;
      (** The slot under the hand passes {!Ace_mail.slot_verdict} for Box 3 slot
          1 occupied, Lv 100, the male mark: species 0x0351 as frlg.ace_setup
          leaves it. *)
  hand_quick : unit -> bool option;
      (** The hand is orange ({!Frlg_readers.Pc_box_screen.hand_quick}). *)
  await_alive : string -> bool;
      (** With the hand on the title, the title reads this name within
          {!alive_timeout_ms}: the game still runs and draws. *)
  close : unit -> unit;  (** B out of the box screen and the PC. *)
}
(** What the trigger reads and presses on the game. *)

val boxes : int
(** 14: the most scrolls that can find a box. *)

val slots : int
(** 30: a box's slots. *)

val alive_timeout_ms : int
(** 3000. *)

val run : game_steps -> log:(string -> unit) -> trigger -> unit
(** Fails as [ace_box_not_found], [ace_partner_missing] (no Pokémon where the
    partner should be), [ace_not_in_slot] (Box 3 slot 1 is not 0x0351),
    [ace_hand_not_quick] (SELECT did not turn the hand orange) or
    [ace_game_stopped] (no box title after the swaps: the game hung or reset).
*)

val box_reading : (Effects.measurements -> 'a option) -> 'a option
(** A read of one frame of {!Frlg_readers.Pc_box_screen}'s probes, subscribed
    for it; [None] when no frame came in a second. *)

val screen_game_steps : log:(string -> unit) -> game_steps
(** The box screen's steps on mGBA's timings: {!Pc_box}'s walk to MOVE POKéMON
    and out, the title read with {!Frlg_text.Box_title.read}, the slot under the
    hand from one frame of {!Frlg_readers.Pc_box_screen}'s probes, the box's
    grid from one frame of {!Frlg_readers.Pc_box_occupancy}'s. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [ace_trigger], args [{"box3_title"?, "partner_box"?, "partner_slot"?}]: the
    box 1-14 and slot 1-30, not Box 3 slot 1. With no [box3_title], Box 3's name
    is the run's [item] option's ({!Ace_presets.run_item}); with neither, it
    fails as [bad_args] before anything is pressed. *)
