(** The next stretch of a walk's way while the last still runs: its source asked
    at every picture, and the way it gives kept until it is due. GamePilot's
    own. *)

type t
(** A walk's source, and the way that waits for its start. *)

(** What the walk is to do at a picture. *)
type due =
  | Run_on  (** what runs goes on *)
  | Take of Way_source.way  (** its sticks go out now *)
  | Lost of string  (** the source gives up, for this *)

val make : Way_source.t -> t
(** Nothing waits yet. *)

val ask : t -> Way_source.asked -> due
(** A way is due from its start on, once no turn of the camera under way would
    be cut. One too late, from too old a picture or from before a battle is
    dropped. *)

val battle_begins : t -> Way_source.asked -> unit
(** Lets the source work out the way after the flee while the battle waits, so
    that {!battle_over} has it at once. *)

val battle_over :
  t -> Way_source.asked -> Sv_rules.Walk_args.stick_move list option
(** The player stands elsewhere, and no way from before holds. The way to run at
    once, where the source tells one: standing, there is no start to wait for.
*)

(** Why a way was dropped; the figures are ms. *)
type dropped =
  | Before_the_flee  (** its picture is from before the last battle *)
  | Too_old of float  (** the age of its picture *)
  | Too_late of float  (** after its start *)

(** What became of the source's answers. *)
type news =
  | Taken of { at_ms : float; worked_out : Stretch_start.worked_out }
      (** its sticks went out at this time *)
  | Dropped of dropped  (** a way that was never run *)
  | Not_known of string  (** the source's reason, once while it stays so *)

val news : t -> news list
(** Since the last call, in order: for the log, once the race is over. *)

val text : news -> string
(** For the log. *)
