(* Sv_readers.Esp_training_screen: the emotion symbol's five colours, the speech
   bubble's edges and the pressed answer, each also under colour shifts, and
   the screens it must not read.

   Fakes: [stats] builds synthetic [Wire.Color_stats] probe results: every
   colour here is a fork ratio times an assumed brightness (a channel sum of
   300 and of 600) with a stddev of 3 per channel. Console frames are read in
   test_esp_training_frames.
   The headroom lines print, for each test, the weakest yes (the least margin
   left inside the ratio's 0.2 or 0.15 under any shift) and the strongest no. *)

open OUnit2
open Matchers
module E = Sv_readers.Esp_training_screen

let flat = 3.

let stats ?(stddev = flat) (c : Wire.rgb) : Wire.probe_result =
  Wire.Color_stats { mean = c; stddev = { r = stddev; g = stddev; b = stddev } }

let of_ratio sum (r : Wire.rgb) : Wire.rgb =
  { r = r.r *. sum; g = r.g *. sum; b = r.b *. sum }

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let clamp v = Float.min 255. (Float.max 0. v)
let map f (c : Wire.rgb) : Wire.rgb = { r = f c.r; g = f c.g; b = f c.b }

(* The usual capture-card shifts: brightness 0.9 and 1.1, one channel plus or
   minus 12, 10% toward mid-grey. *)
let shifts : (string * (Wire.rgb -> Wire.rgb)) list =
  [
    ("none", Fun.id);
    ("x0.9", map (fun v -> clamp (v *. 0.9)));
    ("x1.1", map (fun v -> clamp (v *. 1.1)));
    ("r+12", fun c -> { c with r = clamp (c.r +. 12.) });
    ("r-12", fun c -> { c with r = clamp (c.r -. 12.) });
    ("g+12", fun c -> { c with g = clamp (c.g +. 12.) });
    ("g-12", fun c -> { c with g = clamp (c.g -. 12.) });
    ("b+12", fun c -> { c with b = clamp (c.b +. 12.) });
    ("b-12", fun c -> { c with b = clamp (c.b -. 12.) });
    ("grey10", map (fun v -> (v *. 0.9) +. (128. *. 0.1)));
  ]

let sums = [ 300.; 600. ]

let share (c : Wire.rgb) : Wire.rgb =
  let s = Switch.Solid_color.sum c in
  { r = c.r /. s; g = c.g /. s; b = c.b /. s }

let margin (limits : E.limits) c =
  limits.max_distance -. Switch.Solid_color.distance (share c) limits.ratio

let emotion_of c = E.emotion (measurements [ (E.symbol_id, stats c) ])
let no = equal_to ~printer:string_of_bool false

let show_emotion = function
  | None -> "none"
  | Some E.Red -> "red"
  | Some Yellow -> "yellow"
  | Some Blue -> "blue"
  | Some Green -> "green"
  | Some Grey -> "grey"

(* The weakest margin over every brightness and shift, asserting each reads
   [expect]. *)
let weakest_yes ~what ~(limits : E.limits) ~read ~expect =
  List.fold_left
    (fun weakest sum ->
      List.fold_left
        (fun weakest (name, shift) ->
          let c = shift (of_ratio sum limits.ratio) in
          assert_that (read c)
            (equal_to ~printer:show_emotion
               ~msg:(Printf.sprintf "%s at sum %.0f, shift %s" what sum name)
               expect);
          Float.min weakest (margin limits c))
        weakest shifts)
    Float.infinity sums

let reads_each_emotion _ =
  List.iter
    (fun (e, limits) ->
      (* The grey symbol lies within blue's 0.2, which is tried first. *)
      let expect = Some (if e = E.Grey then E.Blue else e) in
      let weakest =
        weakest_yes ~what:(show_emotion (Some e)) ~limits ~read:emotion_of
          ~expect
      in
      Printf.printf "headroom: emotion %s weakest yes %.3f (to its own ratio)\n"
        (show_emotion (Some e)) weakest)
    E.emotion_limits

let emotion_negatives =
  [
    ("magenta", { Wire.r = 200.; g = 40.; b = 200. }, flat);
    ("purple", { Wire.r = 151.; g = 60.; b = 228. }, flat);
    ( "textured red",
      of_ratio 450. (List.assoc E.Red E.emotion_limits).ratio,
      15. );
  ]

let strongest_no limits_list c =
  List.fold_left
    (fun strongest (limits : E.limits) -> Float.max strongest (margin limits c))
    Float.neg_infinity limits_list

let reads_no_emotion _ =
  List.iter
    (fun (name, c, stddev) ->
      assert_that
        (E.emotion (measurements [ (E.symbol_id, stats ~stddev c) ]))
        (equal_to ~printer:show_emotion ~msg:name None))
    emotion_negatives;
  assert_that (E.emotion (measurements [])) (equal_to None);
  let flat_negatives =
    List.filter (fun (_, _, s) -> s = flat) emotion_negatives
  in
  let strongest =
    List.fold_left
      (fun s (_, c, _) ->
        Float.max s (strongest_no (List.map snd E.emotion_limits) c))
      Float.neg_infinity flat_negatives
  in
  Printf.printf "headroom: emotion strongest no %.3f (negative: outside)\n"
    strongest

(* As the fork: white and black share grey's thirds, within grey's 0.2. *)
let white_and_black_read_grey _ =
  assert_that
    (emotion_of { r = 245.; g = 245.; b = 245. })
    (equal_to (Some E.Grey));
  assert_that
    (emotion_of { r = 10.; g = 10.; b = 10. })
    (equal_to (Some E.Grey))

let bubble left right =
  measurements (List.map2 (fun id s -> (id, s)) E.bubble_ids [ left; right ])

let white = { Wire.r = 245.; g = 245.; b = 245. }

let reads_bubble _ =
  let weakest =
    List.fold_left
      (fun weakest (name, shift) ->
        let c = shift white in
        assert_that
          (E.bubble_shown (bubble (stats c) (stats c)))
          (equal_to ~printer:string_of_bool ~msg:name true);
        Float.min weakest (margin E.bubble_limits c))
      Float.infinity shifts
  in
  Printf.printf "headroom: bubble weakest yes %.3f\n" weakest

let sky = { Wire.r = 100.; g = 180.; b = 240. }

let reads_no_bubble _ =
  (* A sky edge, a textured edge, one edge missing. *)
  assert_that (E.bubble_shown (bubble (stats white) (stats sky))) no;
  assert_that
    (E.bubble_shown (bubble (stats ~stddev:8. white) (stats white)))
    no;
  assert_that
    (E.bubble_shown (measurements [ (List.hd E.bubble_ids, stats white) ]))
    no;
  Printf.printf "headroom: bubble strongest no %.3f (sky)\n"
    (margin E.bubble_limits sky)

let answer_at i c =
  measurements
    (List.mapi
       (fun j id -> (id, stats (if i = j then c else white)))
       E.answer_ids)

let reads_answer_pressed _ =
  let weakest = ref Float.infinity in
  List.iteri
    (fun i _ ->
      List.iter
        (fun sum ->
          List.iter
            (fun (name, shift) ->
              let c = shift (of_ratio sum E.answer_limits.ratio) in
              assert_that
                (E.answer_pressed (answer_at i c))
                (equal_to ~printer:string_of_bool
                   ~msg:(Printf.sprintf "box %d sum %.0f %s" i sum name)
                   true);
              weakest := Float.min !weakest (margin E.answer_limits c))
            shifts)
        sums)
    E.answer_ids;
  Printf.printf "headroom: answer weakest yes %.3f\n" !weakest

let reads_no_answer _ =
  assert_that (E.answer_pressed (answer_at (-1) white)) no;
  let yellow = of_ratio 500. E.answer_limits.ratio in
  let textured =
    measurements
      (List.map (fun id -> (id, stats ~stddev:6. yellow)) E.answer_ids)
  in
  assert_that (E.answer_pressed textured) no;
  Printf.printf "headroom: answer strongest no %.3f (white)\n"
    (margin E.answer_limits white)

let probes_cover_every_box _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that (List.length (E.probes ~picture)) (equal_to 7)

let () =
  run_test_tt_main
    ("Sv_readers.Esp_training_screen"
    >::: [
           "reads each emotion under shifts" >:: reads_each_emotion;
           "reads no emotion" >:: reads_no_emotion;
           "white and black read grey" >:: white_and_black_read_grey;
           "reads the bubble under shifts" >:: reads_bubble;
           "reads no bubble" >:: reads_no_bubble;
           "reads a pressed answer under shifts" >:: reads_answer_pressed;
           "reads no pressed answer" >:: reads_no_answer;
           "probes cover every box" >:: probes_cover_every_box;
         ])
