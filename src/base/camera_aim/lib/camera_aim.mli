(** Turn a free camera until a far landmark sits where the next leg needs it.

    A timed camera turn lands a frame or two apart from run to run; where the
    next leg is too narrow for that, a plan names a far landmark and where its
    left edge sits, and this loop taps the stick (left and right only) until it
    is close enough, at the best of its scales ({!aim_x}).

    Pure: the game is read and driven through {!game_steps}; the probe and the
    stick live with the backend ([Switch.Landmark_aim]), and how far a tap turns
    the camera is the game's ({!tap_rate}). *)

type box = { x : int; y : int; w : int; h : int }
(** A rectangle in 1920x1080 pixels. *)

(** How a template placement is scored, and which scores are the landmark. *)
type matcher =
  | Colour_mse of { max_score : float }
      (** Mean squared colour difference ([core.template_match@1], 0 best): the
          landmark scores [max_score] or less. *)
  | Grey_ncc of { min_score : float; scales : float list }
      (** Grey normalized cross-correlation ([core.template_ncc@1], -1..1, 1
          best): the landmark scores [min_score] or more. Holds in haze. The
          template is matched at each of [scales] (times its size; [[1.0]]
          matches it as cut) and the best score is the placement. *)
  | Colour_reader
      (** No template: the game's own colour reader that the landmark's
          [template] names reads it, one sighting per frame at the landmark's
          centre ([left_px] the centre, [width_px] 0, [score] 1), so [target_x]
          is where its centre sits when the camera is aimed. *)

val is_landmark : matcher -> float -> bool
(** Whether a placement scoring that much is the landmark: any positive score
    for a {!Colour_reader}. *)

val scales : matcher -> float list
(** The template sizes the matcher tries: [[1.0]] for colour difference and a
    colour reader. *)

type landmark = {
  template : string;
      (** The template PNG's file name, in the game's assets folder; for a
          {!Colour_reader} landmark, the reader's name. *)
  area : box;  (** Where on screen to look for it. *)
  target_x : int;
      (** The template's left edge at scale 1.0, in 1920-wide pixels, when the
          camera is aimed. A placement at another scale counts by its centre: as
          the left edge a scale-1.0 template with that centre would have. *)
  tolerance_px : int;  (** How far off [target_x] still counts as aimed. *)
  matcher : matcher;  (** How the template is matched and scored. *)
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

type sighting = {
  scale : float;  (** The template's scale, one of the matcher's {!scales}. *)
  left_px : int;  (** The placement's left edge, in 1920-wide pixels. *)
  width_px : int;
      (** The template's width at [scale], in 1920-wide pixels: the placement is
          [left_px] to [left_px + width_px]. *)
  score : float;  (** Its score, under the landmark's {!matcher}. *)
}
(** The template's best placement at one scale in the landmark's area on one
    frame. *)

val best : matcher -> sighting list -> sighting option
(** The best-scoring sighting (the lowest colour difference, the highest
    correlation); the first of equals. *)

val aim_x : sighting -> int
(** The left edge a scale-1.0 template with the sighting's centre would have. *)

type game_steps = {
  read_sightings : unit -> sighting list;
      (** The template's best placement at each scale on a fresh frame, whatever
          its score, or [[]] when there is no frame or result. *)
  turn : x:float -> hold_ms:int -> unit;
      (** Hold the right stick at [x] for [hold_ms], then let the camera settle.
      *)
  log : string -> unit;
}
(** What aiming reads and does in the game: the template's best placements on a
    fresh frame, and a right-stick hold. *)

(** Why the camera is not aimed. *)
type error =
  | Not_seen of { score : float option }
      (** No placement scores as the landmark; [score] is the best one read. *)
  | Not_aimed of { x : int; taps : int }
      (** Still at [x] ({!aim_x}) after [taps] taps, the most allowed. *)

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
