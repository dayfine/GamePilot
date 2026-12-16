(* Wooloo_flock on frames of Turffield's Gym mission (scenes/wooloo, probed into
   fixtures/scenes.probes.jsonl): the flock at the start, by the left wall,
   bunched at the mat, one Wooloo by the wall, a walk through the flock, the mat
   with no Wooloo before and after the bales fall, sixteen on the mat with the
   board near, far and the camera zoomed in, and the player at the south wall by
   the bucket. fixtures/wooloo.shifted.probes.jsonl holds every frame at
   brightness x0.9 and x1.1, each channel +-12 and in grey 10 levels
   (dev/reader_fixtures/shift_frame.py), and each must find the same wool. The
   test prints the headroom of the reader's thresholds. *)

open OUnit2
open Matchers
open Swsh_readers
module Scenes = Reader_test_scenes

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let fixture name = Image_probe_fixtures.read_image_probes name

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let scenes = load_scenes ()
let theme_frames = (Scenes.theme_frames ~theme:"wooloo" scenes).in_theme

let clean =
  List.map
    (fun (f : Scenes.scene_frame) -> (f.name ^ ".jpg", f.probes))
    theme_frames

let shifted = fixture "fixtures/wooloo.shifted.probes.jsonl"

(* The wool blobs of each frame, counted by eye on the frames with the boxes
   drawn: touching Wooloo make one blob, and the count board's parts that pass
   (board, below) count. *)
let counts =
  [
    ("flock-start.jpg", 12);
    ("flock-left-edge.jpg", 3);
    ("flock-at-mat.jpg", 1);
    ("one-by-wall.jpg", 2);
    ("mat-close-board-cut.jpg", 0);
    ("on-mat-bales-down.jpg", 0);
    ("mat-16-board-far.jpg", 2);
    ("mat-16-board-near.jpg", 3);
    ("mat-16-zoomed.jpg", 2);
    ("south-wall-bucket.jpg", 0);
    ("walk-through-1.jpg", 10);
    ("walk-through-2.jpg", 9);
    ("walk-through-3.jpg", 9);
    ("walk-through-4.jpg", 5);
  ]

(* The player's shirt, in frame pixels. *)
let players =
  [
    ("flock-start.jpg", (960., 576.));
    ("flock-left-edge.jpg", (954., 565.));
    ("flock-at-mat.jpg", (888., 576.));
    ("one-by-wall.jpg", (562., 571.));
    ("mat-close-board-cut.jpg", (960., 576.));
    ("on-mat-bales-down.jpg", (956., 576.));
    ("mat-16-board-far.jpg", (954., 565.));
    ("mat-16-board-near.jpg", (950., 576.));
    ("mat-16-zoomed.jpg", (953., 569.));
    ("south-wall-bucket.jpg", (954., 560.));
    ("walk-through-1.jpg", (961., 532.));
    ("walk-through-2.jpg", (961., 543.));
    ("walk-through-3.jpg", (955., 577.));
    ("walk-through-4.jpg", (955., 576.));
  ]

(* The bucket at the pen's mouth and the sheep pictures on the mat. *)
let buckets =
  [
    ("flock-start.jpg", (365., 978.)); ("south-wall-bucket.jpg", (1107., 804.));
  ]

let mat_pictures =
  [
    ("mat-close-board-cut.jpg", [ (740., 458.); (958., 458.); (1175., 458.) ]);
    ("on-mat-bales-down.jpg", [ (238., 596.); (508., 596.); (777., 596.) ]);
  ]

(* White things that are not wool, in frame pixels: the player, the bucket,
   the mat's pictures, the board's Wooloo picture seen up close. *)
let not_wool =
  List.map
    (fun (image, p) ->
      let more table = Option.to_list (List.assoc_opt image table) in
      ( image,
        (p :: more buckets)
        @ List.concat (more mat_pictures)
        @ if image = "flock-at-mat.jpg" then [ (1090., 243.) ] else [] ))
    players

(* Parts of the count board the reader may keep as wool (Wooloo_flock's doc):
   its Wooloo picture seen from afar, and up close or in brighter light the
   picture or the light wood of its frame and post. They come and go as the
   colours shift. *)
let board =
  [
    ("flock-left-edge.jpg", [ (542., 96.) ]);
    ("flock-at-mat.jpg", [ (1203., 154.); (1064., 354.) ]);
    ("mat-close-board-cut.jpg", [ (276., 310.) ]);
    ("mat-16-board-far.jpg", [ (632., 302.); (856., 185.) ]);
    ("mat-16-board-near.jpg", [ (156., 919.); (34., 929.); (758., 463.) ]);
    ("mat-16-zoomed.jpg", [ (687., 675.) ]);
    ("walk-through-3.jpg", [ (601., 67.) ]);
    ("walk-through-4.jpg", [ (601., 67.) ]);
  ]

let covers (b : Wooloo_flock.blob) (x, y) =
  Float.hypot (x -. b.x) (y -. b.y) <= b.radius

let covered blobs point = List.exists (fun b -> covers b point) blobs

(* Two blobs on the same wool: their circles meet. Touching Wooloo merge or
   split as the colours shift, so a blob's centre moves. *)
let meet (a : Wooloo_flock.blob) (b : Wooloo_flock.blob) =
  Float.hypot (a.x -. b.x) (a.y -. b.y) <= a.radius +. b.radius

let met blobs b = List.exists (meet b) blobs
let read probes = Wooloo_flock.wool (measurements probes)
let base image = Filename.basename image
let labelled table image = Option.value ~default:[] (List.assoc_opt image table)

let no_false_hit image blobs =
  List.iter
    (fun p ->
      assert_bool
        (Printf.sprintf "%s: (%.0f, %.0f) is not wool" image (fst p) (snd p))
        (not (covered blobs p)))
    (labelled not_wool (base image))

let count_case (image, probes) =
  image >:: fun _ ->
  let blobs = read probes in
  assert_that (List.length blobs)
    (equal_to ~printer:string_of_int (List.assoc image counts));
  no_false_hit image blobs

let on_board image (b : Wooloo_flock.blob) =
  List.exists (covers b) (labelled board image)

let wool blobs image = List.filter (fun b -> not (on_board image b)) blobs

(* The shifted frame finds wool where the clean frame does, and nowhere else. *)
let shifted_case (image, probes) =
  image >:: fun _ ->
  let name = base image in
  let want = wool (read (List.assoc name clean)) name in
  let got = wool (read probes) name in
  List.iter
    (fun (b : Wooloo_flock.blob) ->
      assert_bool
        (Printf.sprintf "%s: lost wool at (%.0f, %.0f)" image b.x b.y)
        (met got b))
    want;
  List.iter
    (fun (b : Wooloo_flock.blob) ->
      assert_bool
        (Printf.sprintf "%s: new blob at (%.0f, %.0f)" image b.x b.y)
        (met want b))
    got;
  no_false_hit image got

(* The shirt or the legs: the spot is a blob's centre. *)
let player_tolerance = 40.

let test_cut _ =
  let blobs = read (List.assoc "flock-left-edge.jpg" clean) in
  assert_that
    (List.map (fun (b : Wooloo_flock.blob) -> b.cut) blobs)
    (elements_are [ equal_to false; equal_to true; equal_to true ])

let near_player (image, probes) =
  image >:: fun _ ->
  let px, py = List.assoc image players in
  match Wooloo_flock.player (measurements probes) with
  | Some (x, y) ->
      assert_bool
        (Printf.sprintf "player at (%.0f, %.0f), not (%.0f, %.0f)" x y px py)
        (Float.hypot (x -. px) (y -. py) <= player_tolerance)
  | None -> assert_failure "no player"

(* The kind the reader names the blob covering a labelled point. *)
let kind_at image point =
  Wooloo_flock.read (measurements (List.assoc image clean))
  |> List.find_opt (fun b -> covers b point)
  |> Option.map (fun (b : Wooloo_flock.blob) -> b.kind)

let test_named_kinds _ =
  List.iter
    (fun (image, p) ->
      assert_equal ~msg:(image ^ " bucket") (Some Wooloo_flock.Small)
        (kind_at image p))
    buckets;
  List.iter
    (fun (image, points) ->
      List.iter
        (fun p ->
          assert_equal ~msg:(image ^ " mat picture") (Some Wooloo_flock.Thin)
            (kind_at image p))
        points)
    mat_pictures

let test_every_frame_counted _ =
  let expected =
    List.map
      (fun (image, count) -> (Filename.remove_extension image, count))
      counts
  in
  let check (frame : Scenes.scene_frame) want =
    let blobs = read frame.probes in
    let got = List.length blobs in
    if got <> want then
      Error (Printf.sprintf "expected %d wool blobs, got %d" want got)
    else
      match
        List.find_opt (covered blobs) (labelled not_wool (frame.name ^ ".jpg"))
      with
      | Some (x, y) -> Error (Printf.sprintf "(%.0f, %.0f) is not wool" x y)
      | None -> Ok ()
  in
  match Scenes.check_theme ~theme:"wooloo" ~frames:scenes ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

(* Each measure over its threshold, worst over the blobs kept (all frames,
   the board's parts left out) and nearest over the blobs dropped that fail
   only that measure. *)
type measure = { name : string; value : Wire.Blob_find.blob -> float }

let row (b : Wire.Blob_find.blob) = b.y +. (b.h /. 2.)
let shape = Wooloo_flock.shape

(* As the reader measures a blob cut at the frame's side: by its height. *)
let across (b : Wire.Blob_find.blob) =
  if b.x <= 1. || b.x +. b.w >= 1919. then b.h else b.w

let measures =
  [
    { name = "fill"; value = (fun b -> b.fill /. Wooloo_flock.min_fill b) };
    {
      name = "width";
      value =
        (fun b ->
          let share =
            if Wooloo_flock.in_player_rows (row b) then
              shape.player_row_width_share
            else shape.width_share
          in
          across b /. (share *. Wooloo_flock.expected_width (row b)));
    };
    {
      name = "height";
      value =
        (fun b ->
          b.h /. (shape.height_share *. Wooloo_flock.expected_width (row b)));
    };
  ]

(* The probe's blobs of every frame but those on the board. *)
let raw_blobs images =
  List.concat_map
    (fun (image, probes) ->
      Switch.Find_probe.read (measurements probes) Wooloo_flock.probe_id
      |> List.filter (fun (b : Wire.Blob_find.blob) ->
             let circle : Wooloo_flock.blob =
               {
                 x = b.x +. (b.w /. 2.);
                 y = row b;
                 area = 0.;
                 radius = Float.max b.w b.h /. 2.;
                 cut = false;
                 cut_below = false;
                 kind = Wool;
               }
             in
             not (on_board (base image) circle)))
    images

let headroom images =
  let blobs = raw_blobs images in
  let kept, dropped =
    List.partition (fun b -> Wooloo_flock.kind_of b = Wooloo_flock.Wool) blobs
  in
  List.iter
    (fun m ->
      let only_this b =
        List.for_all (fun o -> o.name = m.name || o.value b >= 1.) measures
      in
      let near =
        List.filter (fun b -> only_this b && m.value b < 1.) dropped
        |> List.fold_left (fun a b -> Float.max a (m.value b)) 0.
      in
      let worst = List.fold_left (fun a b -> Float.min a (m.value b)) 9. kept in
      Printf.printf
        "headroom wooloo %s (over its threshold): kept at least %.2f, dropped \
         by it at most %.2f\n"
        m.name worst near)
    measures

let () =
  headroom (clean @ shifted);
  run_test_tt_main
    ("wooloo flock"
    >::: [
           "every frame counted" >:: test_every_frame_counted;
           "cut at the edge" >:: test_cut;
           "bucket and mat pictures named" >:: test_named_kinds;
         ]
         @ List.map
             (fun ((image, _) as frame) ->
               "player " ^ image >: near_player frame)
             clean
         @ List.map count_case clean
         @ List.map shifted_case shifted)
