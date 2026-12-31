(* Dialog_box's grey band on console A's run frames (2026-12-08 to 12-10,
   images/dialog-box, each redacted to the probed boxes): a person's grey box
   printing and finished, in English and Traditional Chinese; and bright
   blue-white ground under the band, which is no box: Montenevera's snow
   (one frame the failure.png of the run that read it as a box and pressed A
   for 60 s after a wild win) and a stage floor. Whole frames of Area Zero too:
   boxes over dark and bright ground, one with a shout's spiked edge, and an
   Altaria whose white body fills the band as it charges the player. Each frame with its colours
   shifted as another capture card might show it
   (fixtures/dialog-box.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. The headroom of the boxes' band
   and of every frame's edges against the reader's limits is printed. *)

open OUnit2
open Matchers
open Sv_readers

type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let reading probes = Dialog_box.read (measurements probes)

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("grey-in-lab", Printing);
    ("grey-on-the-lawn-arrow", Finished);
    ("grey-in-cave-arrow", Finished);
    ("grey-before-the-station", Printing);
    ("grey-in-station-arrow", Finished);
    ("grey-spiked-by-station", Printing);
    ("grey-over-night-floor-arrow", Finished);
    ("grey-in-cavern-arrow", Finished);
    ("altaria-coming", No_dialog);
    ("altaria-charging", No_dialog);
    ("altaria-fills-the-screen", No_dialog);
    ("altaria-turning-to-battle", No_dialog);
    ("snow-montenevera-failure", No_dialog);
    ("snow-montenevera-after-win", No_dialog);
    ("snow-montenevera-slope", No_dialog);
    ("snow-montenevera-ride", No_dialog);
    ("stage-floor-atticus", No_dialog);
  ]

let frames = fixture "dialog-box"
let shifted = fixture "dialog-box.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let expected_of path = List.assoc_opt (frame_name path) expected

let case (path, probes) =
  path >:: fun _ ->
  assert_that (expected_of path)
    (is_some_and (equal_to ~printer:show_dialog (reading probes)))

let stats id probes =
  Option.get (Switch.Solid_color.stats (measurements probes) id)

let probes_where keep =
  List.filter_map
    (fun (path, probes) ->
      match expected_of path with
      | Some d when keep d -> Some probes
      | _ -> None)
    (frames @ shifted)

let channel_spread (s : Switch.Solid_color.stats) =
  let c = s.mean in
  Float.max c.r (Float.max c.g c.b) -. Float.min c.r (Float.min c.g c.b)

let least (s : Switch.Solid_color.stats) =
  Float.min s.mean.r (Float.min s.mean.g s.mean.b)

let fold f init xs = List.fold_left f init xs
let grey_limit = 18.

let has_a_grey_band probes =
  let band = stats "sv.dialog_band" probes in
  channel_spread band <= grey_limit
  && least band >= 200.
  && Switch.Solid_color.sum band.stddev <= 8.

(* How uneven the less uneven of the two edges is, over its limit: 50 for the
   top, 20 for the bottom. *)
let unevenness probes =
  let over id limit =
    Switch.Solid_color.sum (stats id probes).stddev /. limit
  in
  Float.min
    (over "sv.dialog_top_border" 50.)
    (over "sv.dialog_bottom_border" 20.)

let headroom _ =
  let boxes = probes_where (fun d -> d <> No_dialog)
  and grey_others =
    List.filter has_a_grey_band (probes_where (fun d -> d = No_dialog))
  in
  let bands = List.map (stats "sv.dialog_band") boxes in
  let most f = fold (fun a s -> Float.max a (f s)) 0. in
  let least_of f = fold (fun a s -> Float.min a (f s)) Float.infinity in
  Printf.printf
    "dialog band: boxes spread <= %.1f (limit 18), least channel >= %.1f \
     (limit 200), stddev sum <= %.1f (limit 8)\n\
     dialog edges, over their limit: boxes >= %.2f, as grey but no box <= %.2f\n"
    (most channel_spread bands)
    (least_of least bands)
    (most
       (fun (s : Switch.Solid_color.stats) -> Switch.Solid_color.sum s.stddev)
       bands)
    (least_of unevenness boxes)
    (most unevenness grey_others);
  assert_that
    (List.length boxes, List.length grey_others)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d boxes, %d as grey" a b)
       (80, 13))

let () =
  run_test_tt_main
    ("SV dialog box"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
