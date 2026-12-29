(** One batch of a dodging walk's sticks while it is played: the walk after its
    latest frame, how much of the batch is left, and what ends it. GamePilot's
    own. *)

open Dodge_walk

(** What a frame may end a batch for, besides a turn. *)
type hand_over =
  | Into_tail of int
      (** its moves end off its way, short of the line's end point: it runs this
          many ms more *)
  | Onto_way of Way_source.run  (** the next stretch of its way *)
  | Camera of Sv_ways.Path_sticks.camera_wish
      (** the rest of the same moves, the camera moved in them *)
  | Lost of string  (** its source gave up, for this *)
  | At_the_end  (** its way is run to its end *)

type t = private {
  batch : batch;
  walk : state;  (** after the last frame *)
  hand_over : hand_over option;  (** the first a frame has asked for *)
  turn_due : bool;
      (** {!Dodge_frame.weighed}'s, of the frame that asked for the hand-over,
          or of the last one while none has. True for a walk that stands too,
          though no turn ends its batch. *)
  last_frame_ms : float;  (** 0 before the first *)
}
(** A batch whose sticks have started. *)

val start :
  Sv_place.Walk_estimate.t ->
  state ->
  hold_ms:int ->
  Sv_rules.Walk_args.stick_move list ->
  began_ms:float ->
  Sv_place.Walk_estimate.t * t
(** The last [hold_ms] of these moves, turned by the walk's turn, have started;
    and the estimate, told so. *)

val left_at : t -> float -> int
(** The ms of its moves left at this time ({!Stretch_progress.ms_left}). *)

type looked = {
  estimate : Sv_place.Walk_estimate.t;  (** told what the frame showed *)
  now : t;  (** the batch from now on *)
  ends : bool;  (** whether its sticks are to be stopped, or followed at once *)
}
(** What a frame comes to. *)

val on_frame :
  room:Sv_avoid.Free_way.measured ->
  Sv_place.Walk_estimate.t ->
  t ->
  Effects.measurements ->
  Sv_avoid.Seen_on_run.t ->
  looked
(** A frame ends the batch for a turn or a hand-over: the walk's way first, then
    the end of its line, then its camera. A walk that stands is never turned.
    After a hand-over it still ends at each frame, and its way hears of none;
    that a turn alone ended it is for the caller to remember. *)

val runs_on : t -> bool
(** Whether its sticks run on until the next start: not once the way is lost or
    at its end. *)

val with_walk : t -> state -> t
(** The same batch with this walk in it. *)

val last_seen_ms : t -> float
(** When it was last seen to run: at its last picture of the overworld, or as it
    began when none came. *)

val left_overworld : t -> now:float -> bool
(** Whether the overworld has gone from the pictures by [now]: a door took the
    player, or a loading screen, or a battle is opening. *)
