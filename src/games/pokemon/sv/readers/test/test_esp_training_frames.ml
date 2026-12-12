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
   the fork it is awaited under a shown bubble, and elsewhere sky reads Blue. *)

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
   bubble (the other six spread 9.7 to 10.0); the console's 1080p frames read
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

let values pick id f =
  List.filter_map
    (fun (path, probes) ->
      if pick (frame_name path) then
        Option.map
          (f (frame_name path))
          (Switch.Solid_color.stats (measurements probes) id)
      else None)
    all

let most = List.fold_left Float.max Float.neg_infinity
let least = List.fold_left Float.min Float.infinity

(* The symbol's margin inside its own emotion's 0.2. *)
let symbol_margin name (s : Switch.Solid_color.stats) =
  match emotion_shown name with
  | None -> Float.nan
  | Some e ->
      let limits = List.assoc e E.emotion_limits in
      limits.max_distance
      -. Switch.Solid_color.distance (share s.mean) limits.ratio

let headroom _ =
  let margins = values in_training E.symbol_id symbol_margin
  and symbol_spreads = values in_training E.symbol_id (fun _ -> spread)
  and left_spreads =
    values in_training (List.hd E.bubble_ids) (fun _ -> spread)
  in
  Printf.printf
    "esp training, 640-wide frames, shifts included: symbol's weakest yes %.3f \
     inside its 0.2, spread <= %.1f (limit 40); bubble's left edge spread %.1f \
     to %.1f (limit 10)\n"
    (least margins) (most symbol_spreads) (least left_spreads)
    (most left_spreads);
  assert_bool "symbol inside its limits"
    (least margins > 0. && most symbol_spreads <= 40.)

let () =
  run_test_tt_main
    ("Sv_readers.Esp_training_screen on console frames"
    >::: [
           "12 training frames of 21, every shift" >:: counts;
           "headroom" >:: headroom;
         ]
         @ List.map case frames
         @ List.map shifted_case shifted)
