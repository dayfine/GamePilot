(** Shows every living-dex Pokémon's summary page in turn: from the overworld
    facing a PC, over MOVE POKéMON, the first Pokémon of each living-dex box is
    opened and DOWN goes to the next. DOWN stays in the box it was opened on and
    does nothing on its last Pokémon (pret pokefirered,
    src/pokemon_storage_system.c, [SeekToNextMonInBox]), so each box is opened on
    its own. When DOWN shows no other species, the next slot is opened from the
    box. Moves and saves nothing. New: the fork has no such walk. *)

val action : string
(** ["tour_living_dex"]. *)

val choices : string list
(** What the [boxes] option takes: [all], [kanto] and [later]. *)

val default_choice : string
(** [all]. *)

val boxes_of : string -> int list
(** The boxes of a choice, in national order: [kanto] is
    {!Living_dex_plan.dex_boxes} (#1 to #150), [later] is
    {!Living_dex_plan.later_boxes}, [all] both; [[]] for no choice. *)

val max_seconds : int
(** The longest a page may stay up: 5. *)

val default_seconds : int
(** How long a page stays up: 2. *)

val run :
  log:(string -> unit) ->
  dwell:(unit -> unit) ->
  Release_check.game_steps ->
  int list ->
  (int, Pokemon_engine.Failure.cause) result
(** The boxes toured in this order, [dwell] on each page, the PC closed: how
    many Pokémon showed. Fails as [box_one_unread], {!Release_box.to_title}'s,
    {!Release_box.occupied}'s and {!Release_box.hand_onto}'s causes, or
    [tour_no_summary]. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [tour_living_dex], no args; [boxes] and [seconds] come from the options. *)
