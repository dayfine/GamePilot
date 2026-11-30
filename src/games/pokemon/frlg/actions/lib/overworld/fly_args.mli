(** A ["fly"] action's args, and the party slot whose member flies: the plan's
    own ["slot"], else the run's [--options fly_slot=N].

    Where we deliberately differ from the fork: the fork's AutoStory finds the
    member that knows Fly and remembers it across runs
    (Programs/AutoStory/PokemonFRLG_AutoStoryFieldMoveUsers.cpp); here the slot
    is given for the run and checked at each Fly ({!Fly.fly_row}), and a Fly
    fails at once when it is not given or its member's menu lists no FLY (the
    user's call, 2026-11-30: no memory to invalidate). *)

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

val slot :
  Run_options.t -> request -> (int, Pokemon_engine.Failure.cause) result
(** The slot whose member flies: the plan's, else the run's {!option_key};
    neither fails as [fly_slot_unset] (it repeats), saying to pass
    [--options fly_slot=N]. *)

val plan : request -> slot:int -> Fly.plan
(** The Fly to the request's town by the member in [slot]. *)
