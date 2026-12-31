(** One request to a running daemon on a connection of its own, as the CLI and
    the hub ask a console's daemon something while a program may hold the input
    lease: the request line sent, the first response line read. *)

val request : port:int -> timeout_s:float -> string -> (string, string) result
(** Sends [line] (with its newline) to the daemon at [127.0.0.1:port] and
    returns its first response line, skipping notifications; [Error] when no
    daemon answers there within [timeout_s]. *)

val decode_reply :
  (Wire.json -> ('a, string) result) -> string -> ('a, string) result
(** Decodes one JSON-RPC response line with [of_json], turning a daemon refusal,
    a non-response message, or malformed JSON into an [Error] prefixed with
    ["daemon: "]. *)
