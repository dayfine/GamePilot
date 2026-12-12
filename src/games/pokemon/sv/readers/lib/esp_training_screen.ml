(* The fork file's three reads: the emotion (the symbol box against five colour
   ratios tried red, yellow, blue, green, grey), the bubble (two edge boxes
   flat white or grey; the wait for a new emotion is its negation) and the
   pressed answer (any of four diamond boxes flat yellow). Grey's ratio lies
   within 0.2 of blue's, tried first, so the round-change grey reads Blue, as
   in the fork ("that works": both answer B). *)

type emotion = Red | Yellow | Blue | Green | Grey
type limits = { ratio : Wire.rgb; max_distance : float; max_stddev_sum : float }

(* PokemonSV_ESPEmotionDetector.cpp's boxes. *)
let symbol =
  Switch.Native_box.of_fractions
    { left = 0.297; top = 0.137; width = 0.010; height = 0.016 }

let bubble_left =
  Switch.Native_box.of_fractions
    { left = 0.337; top = 0.144; width = 0.007; height = 0.064 }

let bubble_right =
  Switch.Native_box.of_fractions
    { left = 0.716; top = 0.140; width = 0.008; height = 0.069 }

let answer_left =
  Switch.Native_box.of_fractions
    { left = 0.851; top = 0.753; width = 0.015; height = 0.026 }

let answer_right =
  Switch.Native_box.of_fractions
    { left = 0.943; top = 0.850; width = 0.021; height = 0.022 }

let answer_top =
  Switch.Native_box.of_fractions
    { left = 0.874; top = 0.712; width = 0.014; height = 0.035 }

let answer_bottom =
  Switch.Native_box.of_fractions
    { left = 0.924; top = 0.884; width = 0.016; height = 0.027 }

let symbol_id = "sv.esp.symbol"

let bubble_boxes =
  [ ("sv.esp.bubble.left", bubble_left); ("sv.esp.bubble.right", bubble_right) ]

let answer_boxes =
  [
    ("sv.esp.answer.left", answer_left);
    ("sv.esp.answer.right", answer_right);
    ("sv.esp.answer.top", answer_top);
    ("sv.esp.answer.bottom", answer_bottom);
  ]

let bubble_ids = List.map fst bubble_boxes
let answer_ids = List.map fst answer_boxes

let probes ~picture =
  List.concat_map
    (fun (id, b) -> Switch.Box_color.probe ~picture ~id b)
    (((symbol_id, symbol) :: bubble_boxes) @ answer_boxes)

(* The symbol: within 0.2 of its emotion's ratio, spread at most 40. *)
let emotion_limit ratio = { ratio; max_distance = 0.2; max_stddev_sum = 40. }

let emotion_limits =
  [
    (Red, emotion_limit { r = 0.567; g = 0.2; b = 0.232 });
    (Yellow, emotion_limit { r = 0.529; g = 0.447; b = 0.0258 });
    (Blue, emotion_limit { r = 0.132; g = 0.332; b = 0.536 });
    (Green, emotion_limit { r = 0.323; g = 0.491; b = 0.184 });
    (Grey, emotion_limit { r = 0.219; g = 0.355; b = 0.426 });
  ]

(* A bubble edge: within 0.15 of thirds, the fork's default spread of 10. *)
let bubble_limits =
  {
    ratio = { r = 0.332; g = 0.335; b = 0.332 };
    max_distance = 0.15;
    max_stddev_sum = Switch.Solid_color.solid_max_stddev;
  }

(* A pressed answer box: within 0.2 of its yellow, spread at most 15. *)
let answer_limits =
  {
    ratio = { r = 0.506; g = 0.439; b = 0.054 };
    max_distance = 0.2;
    max_stddev_sum = 15.;
  }

let solid limits (s : Switch.Solid_color.stats) =
  Switch.Solid_color.is_solid ~ratio:limits.ratio
    ~max_distance:limits.max_distance ~max_stddev_sum:limits.max_stddev_sum s

let emotion_of_stats s =
  List.find_map
    (fun (e, limits) -> if solid limits s then Some e else None)
    emotion_limits

let emotion m =
  Option.bind (Switch.Solid_color.stats m symbol_id) emotion_of_stats

let holds m limits id = Switch.Solid_color.holds m id (solid limits)
let bubble_shown m = List.for_all (holds m bubble_limits) bubble_ids
let answer_pressed m = List.exists (holds m answer_limits) answer_ids
