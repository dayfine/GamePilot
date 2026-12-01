(** Screen events that can end a timed stick walk. *)

(** An observation that can stop the walk. *)
type t =
  | Fade_white  (** A white fade. *)
  | Fade_black  (** A black fade. *)
  | Dialog  (** A text box. *)
  | Prompt  (** An interaction prompt. *)

val name : t -> string
(** The name as written in a plan. *)

val of_name : string -> t option
(** Looks up a plan's endpoint name. *)
