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

val parts :
  boxes:int list -> per_slot:Living_dex_tour_args.entry list -> part list
(** These boxes' pages, then these boxes' Pokémon, each list in its order. A
    box's Unown letters come last in it, or only with the other letters where
    [Letters] is asked for; Box 5's A is the species' own and shows in both. *)

val seconds_choices : string list
(** What [box_seconds] and [pokemon_seconds] take. *)

val box_seconds_key : string
(** ["box_seconds"]: how long a box's page stays up. *)

val default_box_seconds : string
(** 2. *)

val pokemon_seconds_key : string
(** ["pokemon_seconds"]: how long a Pokémon's page stays up. *)

val default_pokemon_seconds : string
(** 1.5. *)

type pace = {
  now : unit -> float;  (** In ms. *)
  show_box : unit -> unit;  (** Waits on a box's page. *)
  show_pokemon : since:float -> unit;
      (** Waits out the page asked for at [since]: reading it counts. *)
}
(** How long pages stay up. *)

val run :
  log:(string -> unit) ->
  pace:pace ->
  Release_check.game_steps ->
  part list ->
  (int, Pokemon_engine.Failure.cause) result
(** The parts in this order, at this pace, the PC closed: how many summaries
    showed. Fails as [box_one_unread], {!Release_box.to_title}'s,
    {!Release_box.occupied}'s and {!Release_box.hand_onto}'s causes, or
    [tour_no_summary]. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [tour_living_dex], no args: the boxes ({!Living_dex_tour_args}) and seconds
    come from the options. A list it cannot read fails as [tour_boxes_unread]
    before the PC is opened. *)
