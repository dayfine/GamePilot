(** The party panel of a battle: who is down, and which row acts. A member's HP
    bar starts lit (green, yellow or red) while they stand and is black when
    they are down; the acting row's bars sit further left. A dim bar that is
    neither is a member with a few HP left, who stands. *)

type t = {
  acting_row : int option;
      (** The row whose turn it is, 0 at the top; [None] while an action plays.
      *)
  fallen : Party_member.place list;  (** The places whose member is down. *)
}
(** The panel on one frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The bars' left ends. *)

val read : Effects.measurements -> t option
(** The panel; [None] unless all eight bars read and more are lit than dim (no
    battle, or an animation over the panel). *)
