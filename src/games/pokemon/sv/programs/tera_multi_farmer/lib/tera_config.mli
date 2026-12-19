(** Validated configuration for [sv.tera_multi_farmer]. *)

(** Role a console plays in a Tera Raid multi-farming run. *)
type role =
  | Host  (** Hosts the raid den, shares the link code, and may reset. *)
  | Joiner  (** Joins the host's raid via link code and optionally catches. *)

type t = private {
  rounds : int;  (** Number of rounds to run ([0] means infinite). *)
  host_resets : bool;
      (** When [true], the host resets without saving after each battle. *)
  catch : bool option;
      (** Explicit catch override; [None] uses the role default. *)
  ball : string;  (** Ball name selected when catching the raid boss. *)
  move_slot : int;  (** 1-based move slot used on attacking turns ([1..4]). *)
  cheer_turn : int option;
      (** Optional 1-based battle turn on which to cheer instead of attack. *)
}
(** Validated per-run or per-slot configuration for [sv.tera_multi_farmer]. *)

val default : t
(** Default configuration: infinite rounds, host resets, Poke Ball, slot 1. *)

val make :
  ?rounds:int ->
  ?host_resets:bool ->
  ?catch:bool ->
  ?ball:string ->
  ?move_slot:int ->
  ?cheer_turn:int ->
  unit ->
  (t, string) result
(** Builds and validates a configuration, returning [Error] on out-of-range
    values or an empty ball name. *)

val catch_for_role : t -> role -> bool
(** Effective catch choice for [role]: the explicit [catch] override if set,
    otherwise [true] for {!Joiner} and [not host_resets] for {!Host}. *)

val of_options : Run_options.t -> (t, string) result
(** Reads and validates configuration from parsed {!Run_options.t}. *)

val of_pairs : (string * string) list -> (t, string) result
(** Reads and validates configuration from raw [(key, value)] pairs. *)
