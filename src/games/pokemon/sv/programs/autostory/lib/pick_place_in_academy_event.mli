(** A plan's [pick_place_in_academy] on the Switch
    ({!Sv_actions.Pick_place_in_academy}), its description template read from
    the repo when the event runs, as Live_map_tutorial reads its own. *)

val run :
  backend:Wire.backend ->
  place:Sv_rules.Action.academy_place ->
  max_presses:int ->
  (unit, Engine_run.Failure.cause) result
(** The place picked; a failure of kind ["pick_place_in_academy"] when its
    template is not read, the list does not show, or the place is not reached.
*)
