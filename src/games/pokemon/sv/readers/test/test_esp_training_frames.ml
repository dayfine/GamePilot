(* Sv_readers.Esp_training_screen on console A's first run of the minigame
   (regen_fixture.sh): Scarlet in Traditional Chinese, the Alfornada Gym test
   of 2026-12-12, 640-wide run frames (images/esp-training). Twelve frames of
   the training, three of each emotion (one with its answer pressed, all with
   the bubble shown), and nine others: the overworld, three dialogs, two
   battle frames, the test's title card, black and a dark fade. Each again
   with its colours shifted (fixtures/esp-training.shifted.probes.jsonl).

   A frame's name says what it shows: its emotion first ([other-]: not the
   training) and [pressed] when an answer shows pressed.

   What the reader misreads on these frames is listed, not tuned away
   ([bubble_misreads], [pressed_misreads]); the test fails when a read leaves
   or joins a list. The emotion is read on the training's frames only: as in
   the fork it is awaited under a shown bubble, and elsewhere sky reads Blue.
   The headroom lines print each read's weakest yes and strongest no. *)

open OUnit2
open Matchers
module E = Sv_readers.Esp_training_screen

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let frames = fixture "fixtures/esp-training.probes.jsonl"
let shifted = fixture "fixtures/esp-training.shifted.probes.jsonl"
let all = frames @ shifted
let starts_with prefix name = String.starts_with ~prefix name

let emotion_shown name =
  List.find_map
    (fun (prefix, e) -> if starts_with prefix name then Some e else None)
    [
      ("red-", E.Red);
      ("yellow-", E.Yellow);
      ("blue-", E.Blue);
      ("green-", E.Green);
    ]

let in_training name = Option.is_some (emotion_shown name)

let pressed_shown name =
  List.exists
    (fun prefix -> starts_with prefix name)
    [ "red-pressed"; "yellow-pressed"; "blue-pressed"; "green-pressed" ]

(* 640-wide JPEG frames: on six of the twelve training frames the bubble's
   left edge box spreads 10.4 to 12.3 over the fork's limit of 10 and reads no
   bubble (the other six spread 7.5 to 10.0); the console's 1080p frames read
   it in the run. Black (7, 7, 7) and a dark fade are thirds like the bubble's
   white, with no brightness floor in the fork's test, and read a bubble. *)
let bubble_misreads =
  [
    "blue-bubble";
    "blue-pressed-b";
    "red-bubble-round-two";
    "red-pressed-x";
    "yellow-bubble-round-one";
    "yellow-pressed-a";
    "other-black";
    "other-dark-fade";
  ]

(* The dark fade's near-black boxes and two dialogs' sunlit grass under the
   answer diamond's left box are the pressed yellow's shares. *)
let pressed_misreads =
  [ "other-dark-fade"; "other-dialog-empty-box"; "other-dialog-passed" ]

let show_emotion = function
  | None -> "none"
  | Some E.Red -> "red"
  | Some Yellow -> "yellow"
  | Some Blue -> "blue"
  | Some Green -> "green"
  | Some Grey -> "grey"

let reads_as truth ~misreads name = truth <> List.mem name misreads

let case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path and m = measurements probes in
  if in_training name then
    assert_that (E.emotion m)
      (equal_to ~printer:show_emotion (emotion_shown name));
  assert_that
    (E.bubble_shown m, E.answer_pressed m)
    (equal_to
       ~printer:(fun (b, p) -> Printf.sprintf "bubble %b, pressed %b" b p)
       ( reads_as (in_training name) ~misreads:bubble_misreads name,
         reads_as (pressed_shown name) ~misreads:pressed_misreads name ))

(* Under a shift: the emotion and the pressed answer on every training frame;
   the bubble on every frame read right unshifted (the six at the limit flip
   with the shift); no pressed answer on the others read right unshifted,
   black aside, whose shares are the shift's. *)
let shifted_case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path and m = measurements probes in
  if in_training name then (
    assert_that (E.emotion m)
      (equal_to ~printer:show_emotion (emotion_shown name));
    assert_that (E.answer_pressed m)
      (equal_to ~printer:string_of_bool (pressed_shown name)));
  if not (List.mem name bubble_misreads) then (
    assert_that (E.bubble_shown m)
      (equal_to ~printer:string_of_bool (in_training name));
    if not (List.mem name pressed_misreads) then
      assert_that (E.answer_pressed m)
        (equal_to ~printer:string_of_bool (pressed_shown name)))

let counts _ =
  let count pick =
    List.length (List.filter (fun (p, _) -> pick (frame_name p)) frames)
  in
  assert_that
    ( count in_training,
      count pressed_shown,
      List.length frames,
      List.length shifted )
    (equal_to
       ~printer:(fun (a, b, c, d) ->
         Printf.sprintf "%d training frames (%d pressed) of %d, %d shifted" a b
           c d)
       (12, 4, 21, 9 * 21))

let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev

let share (c : Wire.rgb) : Wire.rgb =
  let s = Switch.Solid_color.sum c in
  { r = c.r /. s; g = c.g /. s; b = c.b /. s }

let most = List.fold_left Float.max Float.neg_infinity
let least = List.fold_left Float.min Float.infinity

(* How much of its limits a box has left, as a share of each limit: the lesser
   of its colour's and its spread's. Positive when the box passes, negative by
   how far it fails. *)
let room (limits : E.limits) (s : Switch.Solid_color.stats) =
  Float.min
    ((limits.max_distance
     -. Switch.Solid_color.distance (share s.mean) limits.ratio)
    /. limits.max_distance)
    ((limits.max_stddev_sum -. spread s) /. limits.max_stddev_sum)

let rooms limits ids m =
  List.filter_map
    (fun id -> Option.map (room limits) (Switch.Solid_color.stats m id))
    ids

(* Both edges must pass; any answer box may; the symbol against its own
   emotion's limits on a training frame, against the nearest of the five
   elsewhere. *)
let bubble_room _ m = least (rooms E.bubble_limits E.bubble_ids m)
let answer_room _ m = most (rooms E.answer_limits E.answer_ids m)

let emotion_room name m =
  let limits =
    match emotion_shown name with
    | Some e -> [ List.assoc e E.emotion_limits ]
    | None -> List.map snd E.emotion_limits
  in
  most (List.concat_map (fun l -> rooms l [ E.symbol_id ] m) limits)

(* The weakest yes and the strongest no of one read over [images]. *)
let yes_and_no ~truth room images =
  let over pick =
    List.filter_map
      (fun (path, probes) ->
        let name = frame_name path in
        if pick (truth name) then Some (room name (measurements probes))
        else None)
      images
  in
  (least (over Fun.id), most (over not))

let print_headroom what ~truth room =
  let yes, no = yes_and_no ~truth room frames
  and shifted_yes, shifted_no = yes_and_no ~truth room all in
  Printf.printf
    "esp training %s: weakest yes %.2f, strongest no %.2f (shifts included: \
     %.2f, %.2f)\n"
    what yes no shifted_yes shifted_no

(* The share of its limits each read has left on the 21 frames (640 wide): a
   yes below 0 or a no above 0 is a misread, by that much. The emotion's no is
   the nine other frames, where it is not awaited. *)
let headroom _ =
  print_headroom "emotion" ~truth:in_training emotion_room;
  print_headroom "bubble" ~truth:in_training bubble_room;
  print_headroom "pressed answer" ~truth:pressed_shown answer_room;
  let left_spreads =
    List.filter_map
      (fun (path, probes) ->
        if in_training (frame_name path) then
          Option.map spread
            (Switch.Solid_color.stats (measurements probes)
               (List.hd E.bubble_ids))
        else None)
      frames
  in
  Printf.printf
    "esp training bubble's left edge spread on the 12 training frames: %.1f to \
     %.1f (limit %.0f)\n"
    (least left_spreads) (most left_spreads) E.bubble_limits.max_stddev_sum;
  let weakest_emotion, _ = yes_and_no ~truth:in_training emotion_room all in
  assert_that (weakest_emotion > 0.)
    (equal_to ~printer:string_of_bool
       ~msg:"the symbol inside its emotion's limits on every training frame"
       true)

let () =
  run_test_tt_main
    ("Sv_readers.Esp_training_screen on console frames"
    >::: [
           "12 training frames of 21, every shift" >:: counts;
           "headroom" >:: headroom;
         ]
         @ List.map case frames
         @ List.map shifted_case shifted)
