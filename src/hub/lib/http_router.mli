(** HTTP request router for [gamepilot ui], decoupled from sockets so every
    endpoint can be exercised directly in unit tests without opening a TCP port.
*)

val route :
  ?manual:Manual_control.t ->
  ?views:Console_view.t ->
  ?caller:Manual_access.caller ->
  ?gate:Run_gate.t ->
  ?header:(string -> string option) ->
  Run_manager.t ->
  string ->
  string ->
  string ->
  int * string * string
(** [(status_code, content_type, resp_body)] for one HTTP request, sent by
    [caller] (default {!Manual_access.nobody}) with headers [header] (default
    none). [manual], [views] turn on manual control and views (403, 404
    without); [gate] (default {!Run_gate.refusing}) admits the runs it starts.
*)
