(** What a battle's words and badges say: whose turn it is, how far the boost
    is, and the message at the top. *)

(** The boost pill under the acting member's name. *)
type boost =
  | Unboosted  (** Only R shows: nothing spent yet. *)
  | Partly  (** L and R show. *)
  | Full  (** Only L shows: no BP is left to spend, or the boost is at MAX. *)

(** A message about the party's last action; each shows for about a second or
    less. *)
type message =
  | Money_received  (** 收到 with a sum. *)
  | Escape_failed  (** 無法脫逃: the party loses the rest of the turn. *)
  | Escaped  (** 順利脫逃: the battle ends. *)

type t = {
  actor : Character.t option;
      (** Whose turn it is; [None] when no list is open or it is none of the
          party. *)
  boost : boost option;  (** [None] when the pill does not show. *)
  message : message option;
}
(** The words and badges on one frame. *)

val probes :
  names:Screen_template.names -> picture:Wire.box -> Wire.probe_spec list
(** The names, badges and messages. *)

val read : party:Character.t list -> Effects.measurements -> t
(** What shows on this frame; [party] are the characters who can act. *)
