(** The arithmetic of the fork's sandwich hand steering
    ([move_sandwich_hand_and_check_if_plates_empty] and its helpers in
    Programs/Sandwiches/PokemonSV_SandwichRoutines.cpp): the box the hand is
    searched in, when it has reached its target, and the stick push toward it.
    The fork's damping term has a factor of 0, so it is left out. Boxes and
    points are normalized 0..1 to the game picture. *)

val initial_box : Wire.box
(** The fork's [HAND_INITIAL_BOX]: where the free hand shows when the minigame
    starts. *)

val hand_box : float * float -> Wire.box
(** The fork's [hand_location_to_box]: a 0.071 x 0.106 box centred on the hand's
    location. *)

val expand_box : Wire.box -> Wire.box
(** The fork's [expand_box]: 4 times as wide and tall, its top left moved up and
    left by 1.5 times the size, kept on screen. The next search looks there. *)

val reached : target:Wire.box -> float * float -> bool
(** Whether the hand at that location is within half the target box's width and
    height of its centre. *)

val push : target:Wire.box -> float * float -> float * float
(** The left stick (x right, y up, each -1..1) that moves the hand at that
    location toward the target's centre: full push from a quarter of the screen
    width away, in proportion nearer, in the screen's 16:9 units. (0, 0) on the
    centre. *)
