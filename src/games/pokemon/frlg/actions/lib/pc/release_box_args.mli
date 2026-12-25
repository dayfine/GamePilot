(** What [release_box] is asked to empty: the box from [--options box] and the
    throwaway species from the plan. Only a holding or intake box may be named
    ({!Living_dex_plan}): Box 3 holds what the ACE program needs, and the others
    are the living dex's or ACE's. New: the fork releases nothing. *)

type t = {
  box : int;  (** One of {!boxes}. *)
  throwaway : string list;
      (** The species slugs that may be released; any other stops the run. *)
}
(** A checked request. *)

val action : string
(** ["release_box"]. *)

val boxes : int list
(** The boxes that may be emptied: 1, 2 and 4. *)

val default_box : int
(** 4, the intake box. *)

val decode :
  options:Run_options.t ->
  Json_field.obj ->
  (t, Pokemon_engine.Failure.cause) result
(** Args [{"throwaway": ["wooper", ...]}] and the [box] option (else
    {!default_box}). Fails as [bad_args] for another box or no species. *)
