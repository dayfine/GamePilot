(** What a PC withdraw presses on each screen it reads, from the overworld
    facing a Pokémon Center's PC to the overworld again with one Pokémon or
    several from the box moved into the party, in one PC session. Pure, so it
    runs in tests against looks made up by hand. New: the fork has no withdraw.
    It reads the screens as {!Pc_deposit_steps} does and keeps its bounds.

    The opening and the walk of the boxes are {!Pc_box_walk}'s. On a slot where
    PKMN DATA names a species the walk takes: A there, A on WITHDRAW (a
    Pokémon's menu's first row, once read), and the game moves it into the
    party's first free slot (pokefirered [Task_WithdrawMon]). Once PKMN DATA is
    blank again (the hand is over the emptied slot), with more to take a wait
    (the party panel slides away first) and the walk on from that slot; with
    nothing left, B through "Continue BOX operations?" (B is NO), the storage
    menu and the PC list to the overworld, seen twice.

    All 14 boxes are searched (pokefirered [TOTAL_BOXES_COUNT]), the nearest
    first: the one the PC opens on, then the one before it (LEFT once on the box
    title), then the one after it (RIGHT twice from there), then RIGHT once for
    each of the other 11, each walked from its first slot. A Pokémon deposited
    when its box was full lands in the next box with room, and Dex Collection's
    23 left both shiny Clefairy two boxes on, where three boxes missed them
    (console B, 2026-11-30). Searching beyond the PC's box is new. Box names are
    not read: a failure names the boxes by where they sit.

    Which Pokémon: the first the hand finds holding nothing, of any species
    ({!start}) or of the one asked for ({!start_for_species}); for several
    ({!start_for_all}), each one the hand finds that a pick still open takes, so
    they join the party in the box's order, not the order asked. A box Pokémon
    holds no Mail (the PC takes none that does), and once withdrawn its mail
    index is 0xFF (pokefirered [BoxMonToMon], src/pokemon.c, sets
    [MON_DATA_MAIL] to [MAIL_NONE]). One holding an item (PKMN DATA prints its
    name) is passed: Retro Mail given to it would ask to switch items; a pick
    holding {!Anything} takes it too. A slot whose panel shows something but no
    species (an egg) is passed, and so is one whose item line did not read. A
    Pokémon's menu gets three looks to read its cursor and first row (its first
    frame did not read on mGBA). Fails when no box Pokémon holding nothing (of a
    species still to be taken) is found in the 14 boxes, after any already
    withdrawn, when a message comes after WITHDRAW ("Your party's full!"), or as
    {!Pc_deposit_steps} on a screen that does not settle. *)

type look = Pc_box_walk.look = {
  view : Frlg_readers.Pc_screen.view;
  label : string option;
  species : string option;
  panel_empty : bool option;
  holds_item : bool option;
}
(** {!Pc_box_walk.look}. *)

(** Whether a box Pokémon holding an item may be taken. *)
type holding =
  | Nothing
      (** Only one whose held-item line is blank: Retro Mail given to it later
          would otherwise ask to switch items. *)
  | Anything
      (** One holding an item too, once the item line reads: for a Pokémon
          withdrawn only to evolve (a wild Shellder can hold a Pearl). *)

type pick = {
  species : string option;  (** A slug; [None]: any species. *)
  holding : holding;
}
(** What a box Pokémon must be to be taken, as PKMN DATA shows it: a selector,
    so a pick can name more of a Pokémon (shiny, a move) once the box screen
    reads it. *)

val any : pick
(** Any species, holding nothing. *)

val of_species : ?holding:holding -> string -> pick
(** This species (a slug, any case), holding nothing unless [holding] says
    otherwise. *)

val named : pick list -> string list
(** The species these picks name, in order; a pick of any species names none. *)

type t
(** Where the withdraw is: opening the PC, walking the box's slots, on a
    Pokémon's menu, waiting for the game to move it, leaving; and what is left
    to take. *)

val start : t
(** At the PC, nothing pressed: the first Pokémon holding nothing is taken. *)

val start_for_species : string -> t
(** At the PC, nothing pressed: the first of this species (a slug, any case)
    holding nothing is taken; any other species is passed. {!start_for_all} of
    one. *)

val start_for_all : pick list -> t
(** At the PC, nothing pressed: one Pokémon for each pick (a pick twice is two
    of it), each holding nothing, in one walk of the boxes; a Pokémon the walk
    finds is taken for the first pick still open that it meets. *)

val next : t -> look -> t * Pc_deposit_steps.press
(** The press for this look, and where the withdraw is once it went in. *)

val withdrawn : t -> string list
(** The species moved into the party so far, the first taken first. *)

val withdraw_row : string
(** ["WITHDRAW POKéMON"], matched in English: another language's game needs its
    own label. *)

val mon_withdraw_row : string
(** ["WITHDRAW"]: a box Pokémon's menu's first row, matched in English as
    {!withdraw_row}. *)

val box_slots : int
(** 30: six columns, five rows (pokefirered [IN_BOX_COUNT]). *)

val max_looks : int -> int
(** The looks {!next} may take for this many Pokémon, the slots walked included:
    the opening's 240 and all 14 boxes walked, and 40 more for each after the
    first. *)
