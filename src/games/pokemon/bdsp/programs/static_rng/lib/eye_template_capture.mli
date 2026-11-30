(** The player's eye targets for {!Static_rng}, each cut once at run time
    ({!Bdsp_readers.Eye_template_cut}, issue #423): at the pedestal before the
    seed search and in the Mystery Space before the [1PK] re-identification, the
    program watches one large box around the player ([core.gray_pixels@1], the
    same in every room) until he has blinked twice, finds where the blinks are,
    cuts the open-eye template there, uploads it and searches a small box around
    it: locate, then track. A room's camera, its light and the player's look
    then need no hand-cut crop and no measured box. A template given by hand
    ([GAMEPILOT_BDSP_PLAYER_EYE_PNG], [GAMEPILOT_BDSP_CHAMBER_EYE_PNG]) is
    located in the same box.

    Not a port: the fork ships hand-cut player-eye templates. *)

type t
(** One eye target: cut, or a given template located, on its first use and kept
    for the run. *)

(** Where the eye is cut. *)
type place =
  | Pedestal  (** at the empty pedestal, before the [0PK] seed search *)
  | Chamber  (** in the Mystery Space, before the [1PK] re-identification *)

val capture_box : Wire.box
(** The one box the eye is looked for in, in every room and for every target:
    about the middle tenth of the frame's width, from half way down to 0.86 of
    its height. It holds the player's whole face wherever console A's rooms have
    framed it (Groudon's, Kyogre's and the Soul Slate's pedestals and chambers),
    including a player one tile nearer the camera than usual at the Soul room's
    tablet. *)

val min_given_score : float
(** 0.8: the score a given template's best placement in {!capture_box} must
    reach. *)

val cut_on_first_use : picture:Wire.box -> id:string -> place:place -> t
(** A target cut from the frames of {!capture_box} the first time {!target} asks
    for it; [id] names its probes and [place] its log lines, its refusal and the
    frame it keeps in the run folder ([eye_template_pedestal.png],
    [eye_template_chamber.png]). The capture's frames go to the run's wire log
    with every other probe result: a fixture for the cut's tests. *)

val given_on_first_use :
  picture:Wire.box -> id:string -> place:place -> string -> t
(** A target for a hand-cut template (its PNG bytes): the first time {!target}
    asks for it, the template is searched for in {!capture_box} for a second and
    its best placement, which must score {!min_given_score}, sets the blink
    readers' box. While it scores less the search goes on, for 15 seconds of
    frames at most; then {!target} fails saying the eye is not in the box. *)

val target : t -> (Bdsp_readers.Eye_blink_reader.target, string) result
(** The target; for a pending one, cuts or locates it now unless that was done.
    [Error] says what the capture saw when no template could be cut or the given
    one was not found. The blink readers' box is the template's window grown by
    a margin for the player's sway ({!Switch.Picture_box.around_pixels}). *)
