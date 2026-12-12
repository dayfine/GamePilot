(** The next sync of the living dex's odd boxes with one game
    (docs/design/HOME-Living-Index-Sync.md): which boxes still hold a species
    the game's dexes list that no sync read under this game, how each box is
    expected to move, how long that takes, and which species need an overflow
    copy because the game did not take the odd-box one. *)

open Home_dex_plan

val wanted : Dex_layout.t -> Slot_audit.game -> int list
(** The National Dex numbers a game's sync is for, in order: the shared section,
    the game's own, and every number of its odd-box range that no section lists.
    The range also holds a few species in none of the game's regional dexes. *)

type box = {
  home_box : int;
  unread : int list;
      (** Slots of wanted species no sync read under this game. *)
  staying : int list;  (** Slots the record has as marked or refused. *)
  moving : int list;  (** The box's other slots, less those recorded empty. *)
  move : Sync_time.box_move;  (** How {!moving} goes around {!staying}. *)
}
(** One odd box to sync. *)

type overflow = {
  national : int;
  place : Home_box.place;  (** The species' slot in the living dex. *)
  why : Slot_audit.outcome;  (** [Marked], [Refused] or [Empty]. *)
}
(** A wanted species whose odd-box copy did not enter the game. *)

type t = {
  game : Slot_audit.game;
  wanted : int;  (** Species the sync is for. *)
  registered : int;  (** Of those, recorded as moved under this game. *)
  boxes : box list;  (** The boxes to sync, in order. *)
  ranges : int list list;
      (** Their boxes as {!Pokemon_home.Box_sync_options.ranges_of_boxes} cuts
          them today: runs of consecutive boxes. *)
  seconds : float;  (** {!Sync_time.session} of {!ranges}. *)
  passes : int list list;
      (** Their boxes in multi-box passes of at most [pass_boxes]. *)
  pass_seconds : float;  (** {!Sync_time.session} of {!passes}. *)
  overflow : overflow list;  (** In National Dex order. *)
}
(** The plan for one game. *)

val make :
  Dex_layout.t -> Slot_audit.t -> Slot_audit.game -> pass_boxes:int -> t
(** The plan from the layout's dex membership and the audit record. With an
    empty record every box holding a wanted species is planned, whole.
    [pass_boxes] (at least 1) is the most boxes one pass deposits: the game's
    empty boxes. *)
