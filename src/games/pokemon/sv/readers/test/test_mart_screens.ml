(* Sv_readers.Mart_screens on console A's Violet at the Area Three Pokécenter's
   Mart (images/mart, 2026-12-09, regen_fixture.sh): five buying lists
   (list-row<N>*: the cursor on rows 0, 1 and 9, the quantity box, the price
   line with its pay prompt) read their row, the clerk's menu
   (clerk-menu-on-buy) reads on "I'd like to buy", and six others read
   neither: the overworld at the counter, the clerk's two dialogs, the map, a
   Star barrage and its bell's Yes/No prompt (upscaled). Each again with its
   colours shifted (fixtures/mart.shifted.probes.jsonl). Headroom, shifts
   included, is printed: each check's weakest yes against its strongest no. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let frames = fixture "fixtures/mart.probes.jsonl"
let shifted = fixture "fixtures/mart.shifted.probes.jsonl"

(* list-row<N>... -> Some N. *)
let expected_row name =
  let prefix = "list-row" in
  if String.starts_with ~prefix name then
    let digit = String.sub name (String.length prefix) 1 in
    int_of_string_opt digit
  else None

let row_case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Mart_screens.list_row (measurements probes))
    (equal_to
       ~printer:(function None -> "none" | Some r -> string_of_int r)
       (expected_row (frame_name path)))

let clerk_case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Mart_screens.clerk_on_buy (measurements probes))
    (equal_to ~printer:string_of_bool
       (String.starts_with ~prefix:"clerk-menu" (frame_name path)))

let counts _ =
  let lists =
    List.length
      (List.filter (fun (p, _) -> expected_row (frame_name p) <> None) frames)
  in
  assert_that
    (lists, List.length frames)
    (equal_to
       ~printer:(fun (l, n) -> Printf.sprintf "%d lists of %d" l n)
       (5, 12));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length frames))

let stats probes id = Switch.Solid_color.stats (measurements probes) id
let all = frames @ shifted
let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev

(* How far a strip is from Menu_colors.yellow (red 200 up, green 150 to 250,
   blue 80 at most): 0 when it passes. *)
let yellow_gap (s : Switch.Solid_color.stats) =
  Float.max 0. (200. -. s.mean.r)
  +. Float.max 0. (s.mean.g -. 250.)
  +. Float.max 0. (150. -. s.mean.g)
  +. Float.max 0. (s.mean.b -. 80.)

(* The footer's distance from its hue, (9, 88, 161)'s shares. *)
let footer_distance (s : Switch.Solid_color.stats) =
  let total = s.mean.r +. s.mean.g +. s.mean.b in
  let d a b = ((a /. total) -. b) ** 2. in
  Float.sqrt (d s.mean.r 0.035 +. d s.mean.g 0.341 +. d s.mean.b 0.624)

let fold f init xs = List.fold_left f init xs
let most = fold Float.max Float.neg_infinity
let least = fold Float.min Float.infinity
let row_id i = Printf.sprintf "sv.mart.list_row%d" i
let is_list (p, _) = expected_row (frame_name p) <> None
let is_clerk (p, _) = String.starts_with ~prefix:"clerk-menu" (frame_name p)

let values pick frames id f =
  List.filter_map
    (fun ((_, probes) as frame) ->
      if pick frame then Option.map f (stats probes id) else None)
    frames

(* The list's cursor strips against every other row strip; the footer's hue
   on lists against other screens'; the clerk's lit row and the strip under
   it against other screens'. *)
let headroom _ =
  let cursor =
    List.concat_map
      (fun (p, probes) ->
        match expected_row (frame_name p) with
        | Some r -> Option.to_list (Option.map spread (stats probes (row_id r)))
        | None -> [])
      all
  and cursor_gap =
    List.concat_map
      (fun (p, probes) ->
        match expected_row (frame_name p) with
        | Some r ->
            Option.to_list (Option.map yellow_gap (stats probes (row_id r)))
        | None -> [])
      all
  and other_rows =
    List.concat_map
      (fun (p, probes) ->
        let cursor = expected_row (frame_name p) in
        List.filter_map
          (fun i ->
            if Some i = cursor then None
            else
              Option.map
                (fun s -> if spread s <= 30. then yellow_gap s else 999.)
                (stats probes (row_id i)))
          (List.init Mart_screens.list_rows Fun.id))
      all
  in
  (* The pay prompt lights the clerk's rows over a list, which the list's
     check refuses. *)
  let not_list f = not (is_list f) in
  let not_clerk f = not (is_clerk f || is_list f) in
  let footer_yes = values is_list all "sv.mart.list_footer" footer_distance
  and footer_no = values not_list all "sv.mart.list_footer" footer_distance
  and clerk_yes = values is_clerk all "sv.mart.clerk_buy" yellow_gap
  and clerk_no =
    values not_clerk all "sv.mart.clerk_buy" (fun s ->
        if spread s <= 30. then yellow_gap s else 999.)
  and sell_yes =
    values is_clerk all "sv.mart.clerk_sell" (fun s ->
        Float.min s.mean.r (Float.min s.mean.g s.mean.b))
  in
  Printf.printf
    "mart list: cursor strip yellow gap <= %.0f (0 passes), spread <= %.0f \
     (limit 30); other strips' gap >= %.0f\n"
    (most cursor_gap) (most cursor) (least other_rows);
  Printf.printf
    "mart footer: hue distance on lists <= %.3f, elsewhere >= %.3f (limit 0.1)\n"
    (most footer_yes) (least footer_no);
  Printf.printf
    "mart clerk: buy row gap <= %.0f, off lists elsewhere >= %.0f; sell row's \
     darkest channel >= %.0f (limit 200)\n"
    (most clerk_yes) (least clerk_no) (least sell_yes);
  assert_that
    (most cursor_gap = 0.
    && least other_rows > 0.
    && most clerk_yes = 0.
    && least clerk_no > 0.)
    (equal_to true)

let missing _ =
  assert_that (Mart_screens.list_row (measurements [])) (equal_to None);
  assert_that (Mart_screens.clerk_on_buy (measurements [])) (equal_to false)

let probes_count _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (List.length (Mart_screens.probes ~picture))
    (equal_to ~printer:string_of_int (4 + Mart_screens.list_rows))

let () =
  run_test_tt_main
    ("Sv_readers.Mart_screens"
    >::: [
           "5 lists of 12 frames, every shift" >:: counts;
           "headroom" >:: headroom;
           "missing probes read nothing" >:: missing;
           "fourteen probes" >:: probes_count;
         ]
         @ List.map row_case (frames @ shifted)
         @ List.map clerk_case (frames @ shifted))
