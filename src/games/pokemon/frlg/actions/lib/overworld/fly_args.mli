(** A ["fly"] action's args, and the party slot whose member flies: the plan's
    own ["slot"], else the run's [--options fly_slot=N], else the first member
    whose moves, read once, include FLY.

    Unlike the fork (PokemonFRLG_AutoStoryFieldMoveUsers.cpp), which remembers
    the Fly user across runs, the slot is found per run and checked at each Fly
    ({!Fly.fly_row}): no memory to invalidate. *)

type request = {
  town : Fly_towns.town;
  slot : int option;  (** The plan's ["slot"] (from 1), if it gives one. *)
}

val decode : Json_field.obj -> (request, string) result
(** A ["fly"] action's args: ["town"] (a town of {!Fly_towns.load}) and,
    optionally, ["slot"]. A ["species"] or a ["menu_row"] is refused: the slot
    names the member, and FLY's row is read off its menu. *)

val option_key : string
(** ["fly_slot"]: the run option that names the slot whose member flies, on
    every program whose plans fly. *)

type game_steps = {
  read_party_moves :
    unit -> (Room_policy.member list, Pokemon_engine.Failure.cause) result;
      (** The party with its moves, read only when no slot is given. *)
}
(** What finding the Fly member reads in the game. *)

val run_slot :
  game_steps -> Run_options.t -> (int, Pokemon_engine.Failure.cause) result
(** The run's {!option_key}, else the slot of the first member whose read moves
    include FLY; none fails as [fly_slot_unset] (it repeats), saying no party
    member knows Fly. *)

val slot :
  game_steps ->
  Run_options.t ->
  request ->
  (int, Pokemon_engine.Failure.cause) result
(** The slot whose member flies: the plan's, else {!run_slot}. *)

val plan : request -> slot:int -> Fly.plan
(** The Fly to the request's town by the member in [slot]. *)
