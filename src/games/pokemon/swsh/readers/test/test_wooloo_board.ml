(* Wooloo_board on frames of Turffield's Gym mission (regen_fixture.sh):
   fixtures/board.probes.jsonl holds the dark blobs of images/board (1080p
   captures of pen 3, the board reading 17/20 from beside the mat to the pen's
   south, and frames without it) and of the Wooloo and pens frames;
   fixtures/board.gray.probes.jsonl the grey pixels of each candidate, for
   images/board and a few of the others (00/20 at pen 1, 16/20 at pen 3, 20/20
   in the last bales' cutscene, a 640x360 run frame). Every frame reads its
   count or nothing, never another. Each read also holds with its greys scaled
   by 0.9 and 1.1, moved by 12 either way and taken 10% toward mid-grey, and
   fixtures/board.shifted.probes.jsonl (images/board with their colours shifted)
   still finds the board's panel among the candidates. The test prints how far
   the greys may move and their contrast shrink before a board no longer
   reads. *)

open OUnit2
open Matchers
open Swsh_readers

let fixture name = Image_probe_fixtures.read_image_probes name
let blobs = fixture "fixtures/board.probes.jsonl"
let grays = fixture "fixtures/board.gray.probes.jsonl"
let shifted = fixture "fixtures/board.shifted.probes.jsonl"
let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let frame image =
  measurements
    (List.assoc image blobs
    @ Option.value ~default:[] (List.assoc_opt image grays))

let read image =
  let m = frame image in
  Wooloo_board.read m (Wooloo_board.candidates m)

let seventeen = Some { Wooloo_board.herded = 17; total = 20 }

let expected =
  [
    ("beside-mat.jpg", seventeen);
    ("cut-at-top.jpg", None);
    ("far-south.jpg", seventeen);
    ("far.jpg", seventeen);
    ("mid-west.jpg", seventeen);
    ("mid.jpg", seventeen);
    ("near.jpg", seventeen);
    ("none-east-of-mat.jpg", None);
    ("none-hedge.jpg", None);
    ("none-south.jpg", None);
    ("none-west-wall.jpg", None);
    ("flock-left-edge.jpg", Some { herded = 0; total = 20 });
    ("mat-16-board-far.jpg", Some { herded = 16; total = 20 });
    ("cutscene-bales-low-angle.jpg", Some { herded = 20; total = 20 });
    ("pen-done-at-mat.jpg", None);
    ("bales-in-top-strip.jpg", None);
  ]

let show = function
  | Some { Wooloo_board.herded; total } -> Printf.sprintf "%d/%d" herded total
  | None -> "none"

let print l =
  String.concat "\n"
    (List.map (fun (i, c) -> Printf.sprintf "%s %s" i (show c)) l)

let test_reads _ =
  assert_that
    (List.map (fun (image, _) -> (image, read image)) grays)
    (equal_to ~printer:print expected)

let with_greys f (g : Wooloo_board_ink.gray) =
  {
    g with
    pixels =
      String.map
        (fun c -> Char.chr (max 0 (min 255 (f (Char.code c)))))
        g.pixels;
  }

let scaled k v = int_of_float (Float.round (k *. float_of_int v))
let moved d v = v + d
let mid_grey = 128
let toward k v = v + scaled k (mid_grey - v)

(* The count each candidate reads with its greys changed by [f]. *)
let read_changed image f =
  let m = frame image in
  let cs = Wooloo_board.candidates m in
  List.concat
    (List.mapi
       (fun i c ->
         match Effects.probe m (Wooloo_board.gray_id i) with
         | Some (Wire.Gray_pixels { width; height; pixels }) ->
             Option.to_list
               (Wooloo_board.count_of
                  (with_greys f { width; height; pixels })
                  c)
         | _ -> [])
       cs)

let changes =
  [
    ("x0.9", scaled 0.9);
    ("x1.1", scaled 1.1);
    ("+12", moved 12);
    ("-12", moved (-12));
    ("grey10", toward 0.1);
  ]

let grey_case (image, count) =
  "greys changed " ^ image >:: fun _ ->
  List.iter
    (fun (name, f) ->
      assert_that
        (List.sort_uniq compare (read_changed image f))
        (equal_to
           ~printer:(fun l ->
             name ^ ": "
             ^ String.concat "," (List.map (fun c -> show (Some c)) l))
           (Option.to_list count)))
    changes

(* The blob of the candidate that reads in the clean frame. *)
let reading_blob image =
  let m = frame image in
  List.filteri
    (fun i _ ->
      match Effects.probe m (Wooloo_board.gray_id i) with
      | Some (Wire.Gray_pixels { width; height; pixels }) ->
          Wooloo_board.count_of { width; height; pixels }
            (List.nth (Wooloo_board.candidates m) i)
          <> None
      | _ -> false)
    (Wooloo_board.candidates m)
  |> List.map (fun (c : Wooloo_board.candidate) ->
         ( c.box.x + c.blob.left,
           c.box.y + c.blob.top,
           c.box.x + c.blob.right,
           c.box.y + c.blob.bottom ))

let inside (x0, y0, x1, y1) (x, y) =
  x >= float_of_int x0
  && x <= float_of_int x1
  && y >= float_of_int y0
  && y <= float_of_int y1

let shifted_case (path, probes) =
  "colours shifted " ^ path >:: fun _ ->
  let image = Filename.basename path in
  let m = measurements probes in
  let panels = reading_blob image in
  let found =
    List.exists
      (fun (c : Wooloo_board.candidate) ->
        let x = c.box.x + ((c.blob.left + c.blob.right) / 2)
        and y = c.box.y + ((c.blob.top + c.blob.bottom) / 2) in
        List.exists (fun p -> inside p (float_of_int x, float_of_int y)) panels)
      (Wooloo_board.candidates m)
  in
  assert_that found (equal_to ~printer:string_of_bool (panels <> []))

let rec widest f k step limit =
  if k + step > limit || not (f (k + step)) then k
  else widest f (k + step) step limit

let grey_limit = 120
let contrast_percent = 100

let headroom () =
  let reading = List.filter (fun (_, c) -> c <> None) expected in
  let holds image change =
    List.sort_uniq compare (read_changed image change)
    = Option.to_list (List.assoc image expected)
  in
  let worst f =
    List.fold_left
      (fun a (image, _) ->
        min a (widest (fun k -> holds image (f k)) 0 4 grey_limit))
      grey_limit reading
  in
  let up = worst moved and down = worst (fun k -> moved (-k)) in
  let flat =
    worst (fun k -> toward (float_of_int k /. float_of_int contrast_percent))
  in
  Printf.printf
    "headroom wooloo board: every board reads with its greys moved up %d and \
     down %d, and its contrast cut by %d%%\n"
    up down flat

let () =
  headroom ();
  run_test_tt_main
    ("wooloo board"
    >::: [ "reads" >:: test_reads ]
         @ List.map grey_case (List.filter (fun (_, c) -> c <> None) expected)
         @ List.map shifted_case shifted)
