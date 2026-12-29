(** The SV walking camera's focal length, the one value every reader and walk
    step that turns a frame's pixels into bearings uses: single taps of known
    yaw (the rate from full circles, {!Camera_turn}) give about 1260 px at 1920
    wide (420 at 640). The earlier 1400 and 367 were each fitted with the
    other's error in the tap rate. GamePilot's own. *)

val full_hd_px : float
(** 1260: the focal length in pixels of a 1920-wide frame. *)

val full_hd_width_px : float
(** 1920: the Switch's frame width. *)

val px : width_px:float -> float
(** The focal length in pixels of a frame [width_px] wide. *)

val widths : float
(** The focal length in frame widths, any width. *)

val degrees_right : float -> float
(** How far right of where the camera looks a full-HD picture's column lies, in
    degrees; negative to the left. *)
