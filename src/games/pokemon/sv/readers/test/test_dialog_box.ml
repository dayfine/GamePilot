(* Dialog_box's grey band on console A's run frames (2026-12-08 to 12-10,
   images/dialog-box, each redacted to the probed boxes): a person's grey box
   printing and finished, in English and Traditional Chinese; and bright
   blue-white ground under the band, which is no box: Montenevera's snow
   (one frame the failure.png of the run that read it as a box and pressed A
   for 60 s after a wild win) and a stage floor. Each frame with its colours
   shifted as another capture card might show it
   (fixtures/dialog-box.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself, but two: brightened by 10%, the
   stage floor and one snow frame clip their green and blue at 255 and come
   within 15 and 17 of neutral, as close as a box with one channel shifted by
   12 (13), and read as a box printing. The band's headroom against the
   reader's limits is printed. *)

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
    ("grey-montenevera-nurse", Printing);
    ("grey-kofu", Printing);
    ("grey-larry-menu", Printing);
    ("grey-levincia-nurse-arrow", Finished);
    ("grey-orthworm-arrow", Finished);
    ("grey-clive-grunt-arrow", Finished);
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

let clipped =
  [ "bright110/stage-floor-atticus.png"; "bright110/snow-montenevera-ride.png" ]

let expected_of path =
  if List.mem path clipped then Some Printing
  else List.assoc_opt (frame_name path) expected

let case (path, probes) =
  path >:: fun _ ->
  assert_that (expected_of path)
    (is_some_and (equal_to ~printer:show_dialog (reading probes)))

let band probes =
  Switch.Solid_color.stats (measurements probes) "sv.dialog_band"

let stats_where keep =
  List.filter_map
    (fun (path, probes) ->
      match List.assoc_opt (frame_name path) expected with
      | Some d when keep d && not (List.mem path clipped) -> band probes
      | _ -> None)
    (frames @ shifted)

let channel_spread (s : Switch.Solid_color.stats) =
  let c = s.mean in
  Float.max c.r (Float.max c.g c.b) -. Float.min c.r (Float.min c.g c.b)

let least (s : Switch.Solid_color.stats) =
  Float.min s.mean.r (Float.min s.mean.g s.mean.b)

let fold f init xs = List.fold_left f init xs

(* Boxes: the most their channels spread (limit 18), the least channel
   (limit 200) and the most the stddevs sum to (limit 8); the rest but the
   two clipped: the least their channels spread. *)
let headroom _ =
  let open Switch.Solid_color in
  let boxes = stats_where (fun d -> d <> No_dialog)
  and others = stats_where (fun d -> d = No_dialog) in
  let max_by f = fold (fun a s -> Float.max a (f s)) 0. in
  let min_by f = fold (fun a s -> Float.min a (f s)) Float.infinity in
  Printf.printf
    "dialog band: boxes spread <= %.1f (limit 18), least channel >= %.1f \
     (limit 200), stddev sum <= %.1f (limit 8); not boxes spread >= %.1f\n"
    (max_by channel_spread boxes)
    (min_by least boxes)
    (max_by (fun s -> sum s.stddev) boxes)
    (min_by channel_spread others);
  assert_that
    (List.length boxes, List.length others)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d boxes, %d not" a b)
       (60, 48))

let () =
  run_test_tt_main
    ("SV dialog box"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
