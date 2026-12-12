(** Reader: the screen of ESP training (Dendra's minigame, the Alfornada Gym
    test), as the fork reads it in
    [VideoGames/PokemonSV/Inference/PokemonSV_ESPEmotionDetector.cpp]:

    - the emotion Dendra shouts, from the colour of the symbol in her speech
      bubble (ESPEmotionReader: five solid colour ratios, each within 0.2 and a
      stddev sum of 40, tried red, yellow, blue, green, grey in that order);
    - whether her speech bubble shows (ESPStartDetector;
      ESPShowNewEmotionDetector is its negation): two thin boxes on the bubble's
      left and right edges, both solid white or grey (the fork's default
      is_solid, 0.15 and 10);
    - whether the player's answer shows pressed (ESPPressedEmotionDetector): any
      of four boxes in the button diamond at the bottom right solid yellow (0.2,
      15).

    Boxes, ratios and limits are the fork's. As in the fork, the grey symbol's
    ratio lies within 0.2 of blue's, which is tried first, so the round-change
    grey usually reads {!Blue} (the fork's comment: "Sometimes picks up the grey
    as well but that works": both answer B); and a white box reads {!Grey}.

    Tested on synthetic colour stats only: neither the fork's repo nor this one
    holds console frames of the minigame (the fork's two
    ESPPressedEmotionDetector test images live in its separate test resources).
    Colour headroom under the usual shifts (brightness 0.9 and 1.1, one channel
    plus or minus 12, 10% toward mid-grey) is printed by the test. *)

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
    the five colours (no bubble, or a frame between two). *)

val bubble_shown : Effects.measurements -> bool
(** Whether Dendra's speech bubble shows (ESPStartDetector); false when either
    edge box is missing. Its negation is ESPShowNewEmotionDetector: the bubble
    vanishes for a moment before each new emotion. *)

val answer_pressed : Effects.measurements -> bool
(** Whether any of the answer diamond's four boxes shows the pressed yellow. *)

(** {1 For tests} *)

val symbol_id : string
(** The symbol box's probe id. *)

val bubble_ids : string list
(** The bubble's left and right edge boxes' probe ids. *)

val answer_ids : string list
(** The answer diamond's left, right, top and bottom boxes' probe ids. *)

type limits = { ratio : Wire.rgb; max_distance : float; max_stddev_sum : float }
(** One of the fork's is_solid tests. *)

val emotion_limits : (emotion * limits) list
(** Each emotion's test, in the order they are tried. *)

val bubble_limits : limits
(** The bubble edges' test. *)

val answer_limits : limits
(** The answer boxes' test. *)
