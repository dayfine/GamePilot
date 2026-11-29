(** The player's eye targets for {!Static_rng}, each cut once at run time
    ({!Bdsp_readers.Eye_template_cut}, issue #423): at the pedestal before the
    seed search and in the Mystery Space before the [1PK] re-identification, the
    program watches the pixels around the eye ([core.gray_pixels@1]) until the
    player has blinked twice, cuts the open-eye template there, uploads it and
    searches a box around it. A room's camera, its light and the player's look
    then need no hand-cut crop. A template given by hand
    ([GAMEPILOT_BDSP_PLAYER_EYE_PNG], [GAMEPILOT_BDSP_CHAMBER_EYE_PNG]) is used
    as it is.

    Not a port: the fork ships hand-cut player-eye templates. *)

type t
(** One eye target: given, or cut on its first use and kept for the run. *)

(** Where the eye is cut. *)
type place =
  | Pedestal  (** at the empty pedestal, before the [0PK] seed search *)
  | Chamber  (** in the Mystery Space, before the [1PK] re-identification *)

val given : Bdsp_readers.Eye_blink_reader.target -> t
(** A target whose template was given. *)

val cut_on_first_use :
  picture:Wire.box -> id:string -> place:place -> Wire.box -> t
(** A target cut from the pixels around [box] (the eye's measured search box,
    relative to the frame) the first time {!target} asks for it; [id] names its
    probes and [place] its log lines, its refusal and the frame it keeps in the
    run folder ([eye_template_pedestal.png], [eye_template_chamber.png]). *)

val target : t -> (Bdsp_readers.Eye_blink_reader.target, string) result
(** The target; for a cut one, cuts it now unless that was done. [Error] says
    what the capture saw when no template could be cut. *)

val capture_box : Wire.box -> Wire.box
(** The pixels watched for a cut: the eye's search box grown so that it holds
    the whole eye opening and a few pixels of sway on every side. *)

val search_box :
  capture:Wire.box ->
  width:int ->
  height:int ->
  Bdsp_readers.Eye_template_cut.cut ->
  Wire.box
(** The blink readers' box for a cut made on [width] x [height] pixels of
    [capture]: the template's window with a margin for the player's sway,
    relative to the frame. *)
