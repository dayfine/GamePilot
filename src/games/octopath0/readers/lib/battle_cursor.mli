(** Where the hand is in a battle's command list or in a skill list. The camera
    sways the list right and up together, so a row is read from the hand's top
    plus a tenth of its left edge. *)

(** The list that is open and the hand's row in it, 0 at the top. *)
type t =
  | Commands of int  (** The main list: {!row_of_command}. *)
  | Skills of int  (** 自己的技能 or 學會的技能. *)

(** A row of the main list. *)
type command =
  | Attack  (** 戰鬥 *)
  | Own_skills  (** 自己的技能 *)
  | Learned_skills  (** 學會的技能 *)
  | Supporters  (** 支援者 *)
  | Items  (** 道具 *)
  | Defend  (** 防禦 *)
  | Escape  (** 脫逃 *)

val row_of_command : command -> int
(** The command's row, 0 to 6. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The hand's blobs. *)

val read : Effects.measurements -> t option
(** The hand's list and row; [None] when no list is open (a target is being
    chosen, or an action plays). *)

val text : t -> string
(** For the log: ["command row 2"]. *)
