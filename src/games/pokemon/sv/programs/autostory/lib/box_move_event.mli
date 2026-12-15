(** A plan's [box_deposit] and [box_withdraw] on the Switch: the party moved
    into or out of the transfer zone ({!Sv_actions.Live_box_party_moves}), the
    box screen already open. *)

val deposit :
  log:(string -> unit) ->
  backend:Wire.backend ->
  Sv_rules.Transfer_zone.t ->
  (unit, Engine_run.Failure.cause) result
(** Deposit into the zone; a failure of kind ["box_deposit"] when it stops. *)

val withdraw :
  log:(string -> unit) ->
  backend:Wire.backend ->
  Sv_rules.Transfer_zone.t ->
  (unit, Engine_run.Failure.cause) result
(** Withdraw from the zone; a failure of kind ["box_withdraw"] when it stops. *)
