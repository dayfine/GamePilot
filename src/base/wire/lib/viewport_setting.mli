(** The daemon's [viewport.set] method (protocol/v1, v1.29): where the game
    picture sits in the frame from now on, for the [hello]s and [subscribe]s
    that follow, as the console's run slot holder pushes it at its start. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a [viewport.set] result. *)

type t = {
  viewport : Probe.box;  (** the picture in the frame, normalized to it *)
  game_width : int;
  game_height : int;  (** its native size ([game_size] on the wire) *)
}
(** The picture in force. *)

val result_of_json : json -> (t, string) result
(** The [viewport.set] result. *)

val json_of_result : t -> json
(** The [viewport.set] result, as {!result_of_json} reads it. *)
