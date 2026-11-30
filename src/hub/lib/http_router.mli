(** HTTP request router for [gamepilot ui], decoupled from sockets so every
    endpoint can be exercised directly in unit tests without opening a TCP port.
*)

val route :
  ?manual:Manual_control.t ->
  ?caller:Manual_access.caller ->
  Run_manager.t ->
  string ->
  string ->
  string ->
  int * string * string
(** [route ?manual ?caller mgr meth path body] returns
    [(status_code, content_type, resp_body)] for one HTTP request. [manual]:
    manual control when the hub turned it on (its routes answer 403 without it);
    [caller]: who sent the request (default {!Manual_access.nobody}). *)
