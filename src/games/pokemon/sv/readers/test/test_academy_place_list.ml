(* Sv_readers.Academy_place_list on console A's Scarlet in Traditional Chinese
   at the Academy dorm room's door (images/academy-place-list, 2026-12-14,
   regen_fixture.sh): the place list with 操場 highlighted on two rows of the
   scrolled list at 1080p and in a 640-wide run frame (the schoolyard- frames) reads the
   list and 操場; with six other places highlighted (the other- frames: the art room,
   whose description starts as 操場's, and the places either side of it among
   them) the list and not 操場. Fifty-five frames of other screens
   (images/talk-menu, dialog-box, main-menu and box-screen) read neither. Each
   again with its colours shifted (fixtures/*.shifted.probes.jsonl). Headroom,
   shifts included, is printed: the description's weakest 操場 against its
   strongest other, and how near the list's colours come to their bounds.
   校長室's search (its template cut from other-principal-run, so that frame's
   score is near-circular) is in the fixtures under its own id: read in the
   description's place, it finds 校長室 on that frame alone.

   And on console A's Violet in English (images/academy-place-list-violet,
   2026-12-15, the list purple, six rows highlighted by hand at 1080p; the
   fixtures academy-place-list-violet*, probed with the two English
   descriptions): the same readings, "Schoolyard" on its row alone and
   "Director's Office" on its own. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let frames = fixture "fixtures/academy-place-list.probes.jsonl"
let shifted = fixture "fixtures/academy-place-list.shifted.probes.jsonl"
let all = frames @ shifted
let violet = fixture "fixtures/academy-place-list-violet.probes.jsonl"

let violet_shifted =
  fixture "fixtures/academy-place-list-violet.shifted.probes.jsonl"

let violet_all = violet @ violet_shifted
let schoolyard name = String.starts_with ~prefix:"schoolyard-" name
let on_list name = schoolyard name || String.starts_with ~prefix:"other-" name
let principal_office name = String.starts_with ~prefix:"other-principal" name
let description_id = "sv.academy_place_list.description"
let principal_id = description_id ^ ".principal_office"

(* The frame's probes with 校長室's search read as the description. *)
let with_principal probes =
  List.filter_map
    (fun (id, r) ->
      if id = description_id then None
      else if id = principal_id then Some (description_id, r)
      else Some (id, r))
    probes

let frame_case (path, probes) =
  let name = frame_name path in
  path >:: fun _ ->
  let m = measurements probes in
  let principal = measurements (with_principal probes) in
  assert_that
    ( Academy_place_list.shown m,
      Academy_place_list.described m,
      Academy_place_list.described principal )
    (equal_to
       ~printer:(fun (a, b, c) ->
         Printf.sprintf "shown %b, 操場 %b, 校長室 %b" a b c)
       (on_list name, schoolyard name, principal_office name))

let counts _ =
  let count pick = List.length (List.filter (fun (p, _) -> pick p) frames) in
  assert_that
    ( count (fun p -> schoolyard (frame_name p)),
      count (fun p -> on_list (frame_name p)),
      List.length frames,
      List.length shifted )
    (equal_to
       ~printer:(fun (a, b, c, d) -> Printf.sprintf "%d, %d, %d, %d" a b c d)
       (3, 9, 64, 9 * 64))

let score ?(id = description_id) probes =
  match List.assoc_opt id probes with
  | Some (Wire.Template_ncc { score; _ }) -> score
  | _ -> Float.nan

let most = List.fold_left Float.max Float.neg_infinity
let least = List.fold_left Float.min Float.infinity

let scores ?id ?(among = all) pick =
  List.filter_map
    (fun (p, probes) ->
      if pick (frame_name p) then Some (score ?id probes) else None)
    among

(* Violet's list, shifts included: each English description on its own row
   against every other frame. *)
let violet_headroom _ =
  let among = violet_all in
  let gap ?id pick =
    ( least (scores ?id ~among pick),
      most (scores ?id ~among (fun n -> not (pick n))) )
  in
  let yes, no = gap schoolyard
  and office_yes, office_no = gap ~id:principal_id principal_office in
  Printf.printf
    "academy place list, Violet: Schoolyard's description correlates >= %.3f, \
     any other <= %.3f; Director's Office's >= %.3f, any other <= %.3f (limit \
     %.2f)\n"
    yes no office_yes office_no Academy_place_list.min_description_score;
  let limit = Academy_place_list.min_description_score in
  assert_that
    (yes >= limit && no < limit && office_yes >= limit && office_no < limit)
    (equal_to true)

let violet_counts _ =
  let count pick = List.length (List.filter (fun (p, _) -> pick p) violet) in
  assert_that
    ( count (fun p -> schoolyard (frame_name p)),
      count (fun p -> on_list (frame_name p)),
      List.length violet,
      List.length violet_shifted )
    (equal_to
       ~printer:(fun (a, b, c, d) -> Printf.sprintf "%d, %d, %d, %d" a b c d)
       (1, 6, 61, 9 * 61))

let description_headroom _ =
  let yes = least (scores schoolyard)
  and no = most (scores (fun n -> not (schoolyard n))) in
  Printf.printf
    "academy place list: 操場's description correlates >= %.3f, any other <= \
     %.3f (limit %.2f)\n"
    yes no Academy_place_list.min_description_score;
  assert_that
    (yes >= Academy_place_list.min_description_score
    && no < Academy_place_list.min_description_score)
    (equal_to true)

(* Among the list's frames: no other place is shown off the list. *)
let principal_headroom _ =
  let id = principal_id in
  let yes = least (scores ~id principal_office)
  and no = most (scores ~id (fun n -> on_list n && not (principal_office n))) in
  Printf.printf
    "academy place list: 校長室's description correlates >= %.3f, any other place \
     <= %.3f (limit %.2f)\n"
    yes no Academy_place_list.min_description_score;
  assert_that
    (yes >= Academy_place_list.min_description_score
    && no < Academy_place_list.min_description_score)
    (equal_to true)

let stats probes id =
  Switch.Solid_color.stats (measurements probes) ("sv.academy_place_list." ^ id)

let on_list_stats ?(among = all) id =
  List.filter_map
    (fun (p, probes) ->
      if on_list (frame_name p) then stats probes id else None)
    among

(* The list's colours, shifts included: each channel's range and the most
   spread, printed beside the bounds in Academy_place_list. *)
let colour_headroom ?among ~label ~frames _ =
  let range id =
    let s = on_list_stats ?among id in
    let ch f = (least (List.map f s), most (List.map f s)) in
    let (r0, r1), (g0, g1), (b0, b1) =
      ( ch (fun (x : Switch.Solid_color.stats) -> x.mean.r),
        ch (fun x -> x.mean.g),
        ch (fun x -> x.mean.b) )
    and blue_over_red =
      least
        (List.map
           (fun (x : Switch.Solid_color.stats) -> x.mean.b -. x.mean.r)
           s)
    and spread =
      most
        (List.map
           (fun (x : Switch.Solid_color.stats) ->
             Switch.Solid_color.sum x.stddev)
           s)
    in
    Printf.printf
      "academy place list%s %s: r %.0f-%.0f, g %.0f-%.0f, b %.0f-%.0f, b-r >= \
       %.0f, spread <= %.0f\n"
      label id r0 r1 g0 g1 b0 b1 blue_over_red spread;
    List.length s
  in
  assert_that
    (List.map range [ "orange"; "sky"; "panel" ])
    (equal_to
       ~printer:(fun l -> String.concat ", " (List.map string_of_int l))
       [ frames; frames; frames ])

let missing _ =
  let m = measurements [] in
  assert_that
    (Academy_place_list.shown m, Academy_place_list.described m)
    (equal_to (false, false))

let probes_count _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (List.length (Academy_place_list.probes ~picture ~description:"t"))
    (equal_to ~printer:string_of_int 4)

let () =
  run_test_tt_main
    ("Sv_readers.Academy_place_list"
    >::: [
           "9 list frames of 64, every shift" >:: counts;
           "description headroom" >:: description_headroom;
           "校長室's headroom" >:: principal_headroom;
           "colour headroom" >:: colour_headroom ~label:"" ~frames:90;
           "Violet: colour headroom"
           >:: colour_headroom ~among:violet_all ~label:", Violet" ~frames:60;
           "missing probes read nothing" >:: missing;
           "four probes" >:: probes_count;
           "Violet: 6 list frames of 61, every shift" >:: violet_counts;
           "Violet: description headroom" >:: violet_headroom;
         ]
         @ List.map frame_case all
         @ List.map frame_case violet_all)
