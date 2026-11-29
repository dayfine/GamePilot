(** The daemon's [shutdown] method (protocol/v1, v1.23): its holder asks the
    daemon to release every button and end, the same on every platform (a signal
    is a hard kill on Windows). *)

type json = Yojson.Safe.t
(** A decoded JSON value: a [shutdown] result. *)

val result_of_json : json -> (bool, string) result
(** The [shutdown] result: whether the daemon is ending. *)

val json_of_result : bool -> json
(** The [shutdown] result, as {!result_of_json} reads it. *)
