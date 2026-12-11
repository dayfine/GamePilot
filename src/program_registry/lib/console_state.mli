(** Console screen state a program expects on entry and leaves on exit, for
    statically checking that consecutive steps of a program sequence connect. *)

(** Where the console is before or after a program run. *)
type t =
  | Switch_home  (** On the Switch HOME menu. *)
  | Switch_home_no_save of string
      (** On Switch HOME with no save data for this delete-save key. *)
  | In_game  (** Inside the program's running game, past its title screen. *)
  | Any  (** Any state from which the HOME button reaches Switch HOME. *)

type endpoints = {
  starts_on : t;  (** State the program expects before pressing anything. *)
  leaves : t;  (** State the console is in when the program passes. *)
}
(** Entry and exit states of one program run. *)

val to_string : t -> string
(** Human-readable label, e.g. ["Switch HOME (no plza save)"]. *)

val fits : after:t -> before:t -> bool
(** [true] when a step that leaves the console in [after] satisfies a next step
    that starts on [before]. *)

val mismatch : after:t -> before:t -> string option
(** [None] when {!fits} holds; [Some msg] explaining the mismatch otherwise. *)
