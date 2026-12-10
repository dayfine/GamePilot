(* Battle_bag on console A's frames (Scarlet in Traditional Chinese, the Bag
   opened in Atticus's battle in 05.21's runs of 2026-12-09, images/battle-bag,
   each redacted to the probed boxes): the list with row 0 lit, the Use box on
   rows 0 and 2, the box fading in over row 0 and row 2, Cancel chosen on row 2,
   and no Bag (the action menu, the field, the party's submenu). Each frame
   with its colours shifted as another capture card might show it
   (fixtures/battle-bag.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. The shares' headroom against
   the reader's limit is printed. *)

open OUnit2
open Matchers
open Sv_readers

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected : (string * Battle_bag.t) list =
  [
    ("scarlet-list-row0", List (Some 0));
    ("scarlet-list-row0-b", List (Some 0));
    ("scarlet-use-row0", Use_box 0);
    ("scarlet-use-row0-b", Use_box 0);
    ("scarlet-use-row2", Use_box 2);
    ("scarlet-use-row2-b", Use_box 2);
    ("scarlet-box-fading-row0", List None);
    ("scarlet-box-fading-row2", List None);
    ("scarlet-cancel-row2", List None);
    ("scarlet-battle-menu", Closed);
    ("scarlet-battle-menu-b", Closed);
    ("scarlet-battle-field", Closed);
    ("scarlet-party-submenu", Closed);
  ]

let show = function
  | Battle_bag.Closed -> "closed"
  | List None -> "list, no row"
  | List (Some r) -> Printf.sprintf "list, row %d" r
  | Use_box r -> Printf.sprintf "Use box on row %d" r

let frames = fixture "battle-bag"
let shifted = fixture "battle-bag.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

(* A box fading in tints the next row's bar: the list then reads its own row
   or no row, never a box. *)
let fading = [ ("scarlet-box-fading-row0", 0); ("scarlet-box-fading-row2", 2) ]

let reads_as name (got : Battle_bag.t) =
  match (List.assoc_opt name fading, List.assoc_opt name expected) with
  | Some r, _ when got = List (Some r) -> Some got
  | _, e -> e

let case (path, probes) =
  path >:: fun _ ->
  let got = Battle_bag.read (measurements probes) in
  assert_that
    (reads_as (frame_name path) got)
    (is_some_and (equal_to ~printer:show got))

let all_rows = List.init Battle_bag.rows Fun.id

(* Each frame's measurements with what it shows. *)
let labelled =
  List.filter_map
    (fun (path, probes) ->
      Option.map
        (fun e -> (e, measurements probes))
        (List.assoc_opt (frame_name path) expected))
    (frames @ shifted)

let shares pick share =
  List.concat_map
    (fun (e, m) ->
      List.filter_map
        (fun i -> if pick e i then Some (share m i) else None)
        all_rows)
    labelled

let least l = List.fold_left Float.min Float.infinity l
let most l = List.fold_left Float.max Float.neg_infinity l

let lit_row (e : Battle_bag.t) i =
  match e with
  | List (Some r) | Use_box r -> r = i
  | Closed | List None -> false

let on_box (e : Battle_bag.t) i = e = Use_box i
let off_box (e : Battle_bag.t) i = e <> Closed && not (on_box e i)

let header_means =
  List.filter_map
    (fun ((e : Battle_bag.t), m) ->
      if e <> Closed then Battle_bag.header_mean m else None)
    labelled

let channel f = List.map f header_means

(* The lit bar, the box's Use and Cancel lines against the limit; off a box,
   the most the three read together on one row (all must hold for a box). The
   Bag header's channels against Scarlet's limits (red from 170, green 60 to
   140, blue to 50). *)
let headroom _ =
  let off_all =
    shares off_box (fun m i ->
        List.fold_left Float.min (Battle_bag.bar_share m i)
          [ Battle_bag.use_share m i; Battle_bag.cancel_share m i ])
  in
  Printf.printf
    "battle bag: lit bar >= %.2f; box Use line >= %.2f, Cancel line >= %.2f; \
     off a box min(bar, Use, Cancel) <= %.2f (limit %.2f); header red >= %.0f, \
     green %.0f..%.0f, blue <= %.0f\n"
    (least (shares lit_row Battle_bag.bar_share))
    (least (shares on_box Battle_bag.use_share))
    (least (shares on_box Battle_bag.cancel_share))
    (most off_all) Battle_bag.lit
    (least (channel (fun c -> c.r)))
    (least (channel (fun c -> c.g)))
    (most (channel (fun c -> c.g)))
    (most (channel (fun c -> c.b)));
  assert_that (List.length labelled)
    (equal_to ~printer:string_of_int (10 * List.length expected))

let () =
  run_test_tt_main
    ("SV battle bag"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
