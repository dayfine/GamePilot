(** What {!Battle_catch_steps} keeps over one FRLG catch battle: the slot on the
    field, the live battle order of the party, the turns and balls counted, and
    the catch state a HUD frame shows with them. GamePilot's own module (not in
    the fork). *)

type t = {
  mutable subscribed : bool;  (** The battle and HUD probes are subscribed. *)
  mutable active_slot : int;  (** 1-based party slot on the field. *)
  party_order : int array;
      (** Live battle order, index 0 active: a switch swaps it with the chosen
          one. *)
  mutable turns : int;  (** Turns used so far. *)
  mutable balls_thrown : int;  (** Balls thrown so far. *)
  mutable last_action_was_throw : bool;  (** The last command threw a ball. *)
  mutable pending_event : Pokemon_catch.Catch_runner.event option;
      (** An event known before the next read (e.g. no balls left). *)
  catch_end : balls_thrown:int -> Pokemon_catch.Catch_runner.event;
      (** Reads the screens after a ball: a catch or not. *)
}
(** Mutable per-battle bookkeeping. *)

val make :
  initial_active_slot:int ->
  catch_end:(balls_thrown:int -> Pokemon_catch.Catch_runner.event) ->
  t
(** Party order 1..6 with [initial_active_slot] in the lead, nothing counted. *)

val battle_index : t -> int -> int option
(** The 0-based battle-list position of a 1-based party slot. *)

val swap_into_lead : t -> int -> unit
(** The member at the battle-list position goes in; the lead takes its place. *)

val observed : t -> Effects.measurements option -> Pokemon_catch.Catch_state.t
(** The catch state a HUD frame shows, with the tracked slot and counts. *)
