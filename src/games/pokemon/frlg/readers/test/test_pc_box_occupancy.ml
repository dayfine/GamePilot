(* Pc_box_occupancy on box screens: console A and B's census runs of
   2026-11-30, 2026-12-01 and 2026-12-10 (the hand on the box title after
   START or a box change, or on a slot), a move run's held hand and egg
   (organize 2026-12-01), console B's box screens of 2026-12-15 (pc_box/:
   Box 1 with the hand on the title and on four slots, Boxes 7 to 10 of the
   s7-evo-pupitar run), mGBA's 16 wallpapers (box-titles/) and the ACE
   setup's boxes. Each name ends in its 30 slots, row by row: 1 holds a
   Pokémon, 0 is empty, x is not checked (the slot the hand points at, whose
   shadow darkens it when empty, and the one above it, under the hand; and
   Box 7's slot 5, empty, which Deoxys's outline beside it reaches: it reads
   occupied once the frame is darkened, a visit to an empty slot). The
   fixtures are probe_images output (regen_fixtures.sh occupancy); the shifted
   fixtures hold every frame at brightness x0.9 and x1.1, each channel +-12
   and in grey 10 levels (dev/reader_fixtures/shift_frame.py), and each must
   read the same. The test prints the headroom of the dark share. *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

(* The slots' marks from a name ending "__<6>-<6>-<6>-<6>-<6>.<ext>". *)
let marks image =
  let base = Filename.remove_extension (Filename.basename image) in
  match String.split_on_char '_' base |> List.rev with
  | mask :: _ ->
      String.to_seq mask |> Seq.filter (fun c -> c <> '-') |> List.of_seq
  | [] -> []

let checked image =
  List.filter
    (fun (_, c) -> c <> 'x')
    (List.mapi (fun p c -> (p, c)) (marks image))

let frame_case label (image, probes) =
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  let m = measurements probes in
  let read =
    Option.map
      (fun occ -> List.map (fun (p, _) -> (p, List.nth occ p)) (checked image))
      (Pc_box_occupancy.occupied m)
  in
  let want = Some (List.map (fun (p, c) -> (p, c = '1')) (checked image)) in
  let show = function
    | None -> "None"
    | Some l ->
        String.concat ""
          (List.map (fun (p, b) -> Printf.sprintf "%d:%b " p b) l)
  in
  assert_that read (equal_to ~printer:show want)

let shares mark images =
  List.concat_map
    (fun (image, probes) ->
      List.filter_map
        (fun (p, c) ->
          if c = mark then Pc_box_occupancy.dark_share (measurements probes) p
          else None)
        (checked image))
    images

let headroom images =
  Printf.printf
    "headroom slot dark share: occupied at least %.4f, empty at most %.4f \
     (limit %.4f)\n"
    (List.fold_left min 1. (shares '1' images))
    (List.fold_left max 0. (shares '0' images))
    Pc_box_occupancy.min_dark_share

let fixture name =
  Image_probe_fixtures.read_image_probes
    (Printf.sprintf "fixtures/occupancy.%s.probes.jsonl" name)

let sets =
  [ "switch"; "switch.shifted"; "mgba"; "mgba.shifted" ]
  |> List.map (fun name -> (name, fixture name))

(* Every set holds both kinds of slot, so no set passes on one answer. *)
let set_has_both (name, images) =
  name ^ " has occupied and empty slots" >:: fun _ ->
  assert_that
    (List.length (shares '1' images) > 0 && List.length (shares '0' images) > 0)
    (equal_to ~printer:string_of_bool true)

let every_name_marks_30 (name, images) =
  name ^ " names mark 30 slots" >:: fun _ ->
  assert_that
    (List.for_all (fun (image, _) -> List.length (marks image) = 30) images)
    (equal_to ~printer:string_of_bool true)

let () =
  headroom (List.concat_map snd sets);
  run_test_tt_main
    ("pc box occupancy"
    >::: List.map set_has_both sets
         @ List.map every_name_marks_30 sets
         @ List.concat_map
             (fun (name, images) -> List.map (frame_case name) images)
             sets)
