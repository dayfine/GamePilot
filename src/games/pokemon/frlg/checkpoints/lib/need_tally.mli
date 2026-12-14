(** The running tally {!Plan_needs} keeps while it walks a plan's events: who
    and what the events use, and what earlier events of the plan already bring
    (a catch, a withdraw, a bought item), so a later use needs nothing of the
    save. Each [action] is the event's action name, kept for the need's [for_].
    Pure. GamePilot's own. *)

type acc = {
  members : (string * string) list;
      (** Species used and the first action using them, newest first. *)
  brought : string list;  (** Species an earlier event brings in. *)
  money : (int * string) list;  (** Money spent, and on what. *)
  items : (string * string) list;
      (** Each bag item used beyond what was bought, once per use. *)
  bought : (string * int) list;  (** Items bought or picked up, not yet used. *)
  knows : (string * string) list;  (** Field moves used, and by which action. *)
  badges : (string * string) list;  (** Badges a field move needs. *)
  deposits : (string * string) list;
      (** Species deposited, which must hold no mail. *)
  without_mail : string option;
      (** The first deposit of a member holding no mail. *)
  capture_extras : Need.t list;
      (** A capture's needs beyond balls and species ({!Capture_needs}). *)
}
(** What the plan's events so far use and bring. *)

val empty : acc
(** Nothing used, nothing brought. *)

val field_move_users : (string * string) list
(** {!Frlg_actions.Action_args.field_move_users}. *)

val use_move : string -> acc -> string -> acc
(** The move is known by someone in the party (once per move). *)

val field_move : string -> acc -> acc
(** The field move the action uses ({!field_move_users}) is known. *)

val use_badge : string -> acc -> acc
(** The badge the action's field move needs, if any, is held. *)

val bring : string list -> acc -> acc
(** The species come into the party: later uses of them need nothing. *)

val use_member : string -> acc -> string -> acc
(** The species is in the party, unless an earlier event brings it. *)

val use_action_member : string -> acc -> Frlg_actions.Action_args.member -> acc
(** {!use_member} for a member named by species; a slot needs nothing. *)

val deposit : string -> acc -> string -> acc
(** The species is deposited: it must hold no mail, unless it was brought. *)

val use_item : string -> acc -> string -> acc
(** One of the item is used: from what was bought, else from the bag. *)

val use_items : string -> acc -> string -> int -> acc
(** {!use_item} [count] times. *)

val gain : acc -> string * int -> acc
(** The quantity of the item comes into the bag (bought or picked up). *)
