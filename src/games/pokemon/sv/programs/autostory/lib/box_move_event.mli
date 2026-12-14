(** A plan's [box_deposit] and [box_withdraw] on the Switch: the party moved
    into or out of the transfer zone ({!Sv_actions.Live_box_party_moves}), the
    box screen already open. *)

val run :
  log:(string -> unit) ->
  backend:Wire.backend ->
  Sv_rules.Action.t ->
  (unit, Engine_run.Failure.cause) result
(** The move [Box_deposit] or [Box_withdraw] names; a failure of kind
    ["box_deposit"] or ["box_withdraw"] when it stops. Any other action fails as
    a dispatch error. *)
