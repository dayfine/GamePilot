(** A configured console as the hub lists it ([GET /api/consoles]): its
    hardware's health, who holds it by its claim
    (docs/design/Console-Control.md, "The console's claim"), and the run the hub
    or the process table knows of. The claim is the truth; the claim's Stop
    token is never shown. *)

val claim_json : Console_claim.Claim.state -> Yojson.Safe.t
(** ["state"]: ["free"], ["held"] or ["unreadable"]; when held, the holder's
    [kind] (["run"] or ["session"]), [id], [owner], [since_ms], the owner who
    asked it to stop ([stop_asked_by], or null) and its daemon's [watch_port]
    (or null); when unreadable, [error]. *)

val status :
  ?occupied:bool ->
  claim:Console_claim.Claim.state ->
  ready:bool ->
  active:bool ->
  unit ->
  string
(** ["running"] for a run holding the claim or a run the hub knows of,
    ["session"] for a session, ["held"] for a claim that cannot be read,
    ["occupied"] when an app outside GamePilot holds it ([occupied], default
    false: {!Console_occupant}), else ["ready"] or ["offline"] by the hardware.
*)

val json :
  active_run:(Console_config.console -> Yojson.Safe.t option) ->
  claim:(Console_config.console -> Console_claim.Claim.state) ->
  keepawake:
    (Console_config.console -> Console_claim.Keepawake_toggle.toggled option) ->
  ?occupant:(Console_config.console -> Console_occupant.t option) ->
  Console_config.console ->
  Yojson.Safe.t
(** One console of [GET /api/consoles]: [id], [name], [ready], [status],
    [detail], [watch_port], [active_run], [claim], [occupant] (an app outside
    GamePilot holding it, {!Console_occupant.to_json}, or null), [keepawake]
    (the toggle in force, {!Keepawake_api.toggled_json}) and its backend's
    fields. *)
