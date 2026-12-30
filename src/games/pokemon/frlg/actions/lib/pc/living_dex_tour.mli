(** Shows the living dex on screen, from the overworld facing a PC, over MOVE
    POKéMON: each box's page, then the summary of every living-dex Pokémon and
    Unown letter, in order. DOWN on a summary goes to the box's next Pokémon and
    never leaves the box (pret pokefirered, src/pokemon_storage_system.c,
    [SeekToNextMonInBox]). When it shows no other species, the next slot is
    opened from the box; among the Unown, which share a name, DOWN is trusted.
    Moves and saves nothing. New: the fork has no such walk. *)

val action : string
(** ["tour_living_dex"]. *)

type stop = {
  box : int;
  slots : int list;  (** From 0, in order, no occupied one left out between. *)
  one_species : bool;  (** All of one species: DOWN is not checked. *)
}
(** Pokémon of one box shown one by one; empty slots are passed. *)

(** One part of the tour. *)
type part =
  | Pages of int list  (** Each box's page, the hand on its title. *)
  | Pokemon of stop list  (** Each Pokémon's summary. *)

val whole : int -> stop
(** Every slot of a box. *)

val choices : string list
(** What the [show] option takes: [all], [pages], [kanto], [later], [unown]. *)

val default_choice : string
(** [all]. *)

val parts_of : string -> part list
(** A choice's parts: [pages] is all 14 boxes, [kanto] #1 to #150, [later] the
    species past #151, [unown] the letters A to Z, ! and ? ({!Unown_slots}),
    [all] the four in that order; [[]] for no choice. *)

val max_seconds : int
(** The longest a page may stay up: 5. *)

val default_seconds : int
(** How long a page stays up: 2. *)

val run :
  log:(string -> unit) ->
  dwell:(unit -> unit) ->
  Release_check.game_steps ->
  part list ->
  (int, Pokemon_engine.Failure.cause) result
(** The parts in this order, [dwell] on each page, the PC closed: how many
    summaries showed. Fails as [box_one_unread], {!Release_box.to_title}'s,
    {!Release_box.occupied}'s and {!Release_box.hand_onto}'s causes, or
    [tour_no_summary]. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [tour_living_dex], no args; [show] and [seconds] come from the options. *)
