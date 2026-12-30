(** The part of the picture a probe reads, in shares of its width and height. *)

type t = { x : float; y : float; w : float; h : float }
(** Left, top, width and height. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** A box object [{x, y, w, h}]; a missing field is an [Error]. *)

val to_json : t -> Yojson.Safe.t
(** A box object, as {!of_json} reads it. *)
