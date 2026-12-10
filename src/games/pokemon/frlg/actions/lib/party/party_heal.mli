(** Reading party HP and status on the party screen and picking per-member heal
    items: a revive for a fainted member, a status item for a status badge, a
    potion when HP is below a threshold, nothing otherwise. GamePilot's own (not
    in the fork). *)

type config = {
  slots : int list option;
      (** 1-based slots to inspect, or [None] for every occupied slot. *)
  status_item : string;  (** Item slug used on a statused member. *)
  hp_item : string option;
      (** Optional item slug used when a member's HP is below [hp_threshold]. *)
  hp_threshold : float;
      (** HP fraction below which [hp_item] is used (default 0.75). *)
  revive_item : string;
      (** Item slug used on a fainted member (0 HP), followed by [hp_item]. *)
}
(** Healing configuration for {!plan} and {!run}. *)

type heal_action = {
  slot : int;  (** 1-based party slot to heal. *)
  item : string;  (** Item slug to use on [slot]. *)
}
(** One planned item use on a party slot. *)

type game_steps = {
  read_party_health : unit -> Frlg_readers.Party_health.member_health list;
      (** Opens the party screen, reads HP and status, and closes back to the
          overworld. *)
  count_item : string -> int option;
      (** From the overworld to the overworld: how many of the item the Bag
          holds, [None] when the count did not read. *)
  use_item : item:string -> slot:int -> unit;
      (** Uses [item] from the Bag on 1-based [slot]. *)
  log : string -> unit;  (** Log sink. *)
}
(** Game reads and actions {!run} uses. *)

val default_hp_threshold : float
(** 0.75: default HP fraction below which [hp_item] is used. *)

val of_args : where:string -> Json_field.obj -> (config, string) result
(** Decodes ["heal_party"] args: optional ["status_item"] (default
    ["full-heal"]), ["hp_item"], ["hp_threshold"] (in 0.0..1.0), ["revive_item"]
    (default ["revive"]) and ["slots"] (1..6). *)

val plan :
  config -> Frlg_readers.Party_health.member_health list -> heal_action list
(** Pure decision: per-member heal actions in slot order, skipping healthy
    members and avoiding a second HP item when ["full-restore"] already cures
    both. *)

val run : game_steps -> config -> heal_action list
(** Reads party health once, uses each item in {!plan} on its member, and
    returns the uses made. An item the Bag holds none of is skipped with a log
    line, leaving that member unhealed; one whose count does not read is used
    anyway. *)

val live_game_steps : log:(string -> unit) -> game_steps
(** Console {!game_steps} over {!Frlg_readers.Party_health} and
    {!Party_actions.use}. *)

val heal_party : log:(string -> unit) -> config -> unit
(** Runs {!run} with {!live_game_steps}. *)
