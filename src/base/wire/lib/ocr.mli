(** The params and result of [core.ocr@1] (protocol v1.38): the text of one line
    in a picture. The daemon knows no words; the program matches the text
    against those it expects. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe object's fields or a result object. *)

type params = {
  invert : bool;  (** read the negative: light text on a coloured ground *)
  min_dt_ms : float;  (** least time between two pictures read *)
}
(** What a [core.ocr@1] probe asks the daemon for. *)

type t = {
  seq : int;  (** the frame read, which an earlier frame may have brought *)
  t_ms : float;  (** that frame's time *)
  text : string;  (** UTF-8, empty when the model sees none *)
  confidence : float;  (** its characters' mean probability, 0 for no text *)
}
(** One line read. *)

val kind : string
(** ["core.ocr@1"]. *)

val params : ?invert:bool -> ?min_dt_ms:float -> unit -> (params, string) result
(** The params, [invert] off and [min_dt_ms] 0 by default; an error when
    [min_dt_ms] is negative or not finite. *)

val params_of_json : string -> json -> (params, string) result
(** The params in a probe object; [what] names it in errors. *)

val params_fields : params -> (string * json) list
(** The probe object's fields for these params. *)

val of_json : string -> json -> (t, string) result
(** Reads a result object; [what] names it in errors. *)

val to_json : t -> json
(** The result object, as the daemon sends it. *)
