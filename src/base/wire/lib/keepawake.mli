(** The daemon's [keepawake.set] method (protocol/v1, v1.26): the console's
    holder tells its daemon which keep-awake is in force (the toggle's, or a
    run's default), on a connection of its own; the daemon never knows why. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a [keepawake.set] result. *)

type setting = {
  seconds : int;  (** how long the console idles before a press; 0 = off *)
  key : string;  (** a button's name, or ["RStickNudge"] *)
}
(** The keep-awake a daemon presses. *)

val result_of_json : json -> (setting, string) result
(** The [keepawake.set] result: the setting in force now. *)

val json_of_result : setting -> json
(** The [keepawake.set] result, as {!result_of_json} reads it. *)
