(** The camera turned back onto the view a walk had just before a wild battle,
    by the far band ({!Sv_readers.Far_band}): in the battle menu, which has no
    timer and shows the scene behind it, and again in the overworld after the
    flee. GamePilot's own: the fork has no such step. Unlike {!Flee_reaim} it
    needs no landmark: the walk's last overworld view is the reference.

    Area Zero's battles open the camera within 3 degrees of the walk's and a
    flee keeps the battle's, so most battles need no tap; the taps are for one
    that opens turned. Whether the right stick turns the camera in the battle
    menu is not yet seen on the console: a tap that turns it less than
    {!still_deg} gives up ([Camera_still]). *)

(** Where the camera is turned back. *)
type stage =
  | In_battle_menu  (** Before Run, the menu up. *)
  | After_flee  (** Back in the overworld, standing. *)

type game_steps = {
  kept_view : unit -> Sv_readers.Gray_pgm.t option;
      (** The far band of the last overworld frame the walk saw before the
          battle; [None] when it kept none. *)
  read_view : unit -> Sv_readers.Gray_pgm.t option;
      (** The far band on a fresh frame. *)
  turn : x:float -> hold_ms:int -> unit;
      (** Hold the right stick at [x] for [hold_ms], then let the camera settle.
      *)
  log : string -> unit;
}
(** What turning back reads and does in the game. *)

(** Why the camera was not turned back; the walk goes on regardless. *)
type error =
  | No_kept_view  (** The walk kept no view before the battle. *)
  | View_unread of int
      (** The views do not match ({!Sv_readers.Far_band.measure}), after this
          many taps. *)
  | Camera_still of float
      (** A tap left the yaw where it was, this many degrees off. *)
  | Not_within of float  (** {!most_taps} taps left it this many degrees off. *)

val tolerance_deg : float
(** 3: within it the camera counts as back (the shortest tap turns about 3.6).
*)

val most_taps : int
(** 4. *)

val still_deg : float
(** 1: a tap that changes the yaw less than this did not turn the camera. *)

val stage_name : stage -> string
(** ["battle menu"] or ["after the flee"]. *)

val error_text : error -> string
(** One line for the log. *)

val face_kept_view :
  game_steps -> Camera_aim.tap_rate -> stage -> (float, error) result
(** Tap the camera toward the kept view until within {!tolerance_deg}: [Ok] with
    the yaw left, degrees, > 0 right. Each tap is {!Camera_aim.tap_ms} of the
    yaw's pixels at the picture's centre. *)
