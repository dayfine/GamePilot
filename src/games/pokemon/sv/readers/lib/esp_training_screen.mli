(** Reader: ESP training's screen (Dendra's minigame, the Alfornada Gym test):
    the emotion she shouts (her bubble symbol's colour), whether her bubble
    shows, and whether the player's answer shows pressed. Port of the fork's
    [VideoGames/PokemonSV/Inference/PokemonSV_ESPEmotionDetector.cpp]; its
    boxes, ratios and limits. On 640-wide run frames the bubble's left edge
    spreads about the limit of 10 and half read no bubble; black reads a bubble
    and Grey. *)

(** An emotion Dendra shouts, by its symbol's colour. *)
type emotion =
  | Red  (** Angry: answered with X. *)
  | Yellow  (** Joy: answered with A. *)
  | Blue  (** Surprised: answered with B. *)
  | Green  (** Excited: answered with Y. *)
  | Grey  (** No emotion: the round changes. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The symbol box, the bubble's two edge boxes and the four answer boxes. *)

val emotion : Effects.measurements -> emotion option
(** The emotion the bubble's symbol shows; [None] when the symbol box is none of
    the five colours (no bubble, or a frame between two). Meaningful only while
    the training shows ({!bubble_shown}): elsewhere sky reads [Blue]. *)

val bubble_shown : Effects.measurements -> bool
(** Whether Dendra's speech bubble shows: its left and right edges are both flat
    white. False when either edge box is missing. The bubble vanishes for a
    moment before each new emotion, so a false between two trues is the next
    emotion coming. *)

val answer_pressed : Effects.measurements -> bool
(** Whether any of the answer diamond's four boxes shows the pressed yellow.
    Meaningful only while the training shows ({!bubble_shown}): elsewhere sunlit
    grass under the boxes reads pressed. *)

(** {1 For tests} *)

val symbol_id : string
(** The symbol box's probe id. *)

val bubble_ids : string list
(** The bubble's left and right edge boxes' probe ids. *)

val answer_ids : string list
(** The answer diamond's left, right, top and bottom boxes' probe ids. *)

type limits = {
  ratio : Wire.rgb;
      (** The colour looked for, as channel shares: red, green and blue each
          over their sum, adding up to 1. *)
  max_distance : float;
      (** The furthest (Euclidean) the box's mean's shares may lie from [ratio].
      *)
  max_stddev_sum : float;
      (** The most the box's three channel standard deviations (0 to 255 each)
          may add up to: how flat it must be. *)
}
(** What decides that a box is one flat colour: the box passes when its mean
    colour is near enough to [ratio] and it is flat enough. *)

val emotion_limits : (emotion * limits) list
(** Each emotion's symbol colour, in the order they are tried. *)

val bubble_limits : limits
(** The bubble edges' white. *)

val answer_limits : limits
(** The answer boxes' pressed yellow. *)
