(** Turn a free camera until a far landmark sits where the next leg needs it.

    An open-loop camera turn (one timed right-stick hold) lands the camera one
    of two frames apart from run to run (SwSh 02.01's door, 2026-12-05). Where
    the next leg is too narrow for that spread, a plan names a landmark: a
    template of something far away and where its left edge sits when the camera
    points the right way. This loop taps the stick toward it until it is close
    enough. It only turns the camera left and right; it does not move the player
    or tilt the camera.

    Pure: the game is read and driven through {!game_steps}; the landmark's
    probe and the stick live with the backend ([Switch.Landmark_aim]), and how
    far a tap turns the camera is the game's ({!tap_rate}). *)

type box = { x : int; y : int; w : int; h : int }
(** A rectangle in 1920x1080 pixels. *)

type landmark = {
  template : string;
      (** The template PNG's file name, in the game's assets folder. *)
  area : box;  (** Where on screen to look for it. *)
  target_x : int;
      (** The template's left edge, in 1920-wide pixels, when the camera is
          aimed. *)
  tolerance_px : int;  (** How far off [target_x] still counts as aimed. *)
  max_score : float;
      (** The worst template-match score (mean squared error, 0 best) that is
          still the landmark. *)
}
(** A far landmark a plan aims the camera at. *)

type tap_rate = {
  ms_per_hundred_px : int;
      (** About how many ms of full tilt move the landmark 100 px, a little
          under so a tap does not overshoot. *)
  min_tap_ms : int;  (** The shortest tap the game turns on reliably. *)
  max_tap_ms : int;  (** The longest single tap. *)
  min_tap_px : int;
      (** How far the shortest tap moves the landmark, measured: a tolerance
          under half of it lets the aim bounce across the target. *)
  right_moves_scene_left : bool;
      (** Whether turning the stick right moves the scene left (SwSh: yes). *)
}
(** How a game's camera answers right-stick taps. *)

type game_steps = {
  read_left_px : unit -> int option;
      (** The landmark's left edge on a fresh frame, 1920-wide pixels, or [None]
          when it is not on screen. *)
  turn : x:float -> hold_ms:int -> unit;
      (** Hold the right stick at [x] for [hold_ms], then let the camera settle.
      *)
  log : string -> unit;
}
(** What aiming reads and does in the game: the landmark's place on a fresh
    frame, and a right-stick hold. *)

(** Why the camera is not aimed. *)
type error =
  | Not_seen  (** The landmark is not on screen. *)
  | Not_aimed of { x : int; taps : int }
      (** Still at [x] after [taps] taps, the most allowed. *)

val error_code : error -> string
(** ["landmark_not_seen"] or ["camera_not_aimed"]. *)

val error_detail : landmark -> error -> string
(** What went wrong, with the landmark's place and target. *)

val check_tolerance : tap_rate -> landmark -> (unit, string) result
(** [Error] when [landmark]'s tolerance is under half the shortest tap's
    movement: the aim would bounce across the target until it gives up. *)

val tap_ms : tap_rate -> int -> int
(** The hold for an offset of that many pixels, between the rate's shortest and
    longest tap. *)

val align : game_steps -> tap_rate -> landmark -> (unit, error) result
(** Tap the camera toward the landmark's target until it is within tolerance, at
    most 10 taps. *)
