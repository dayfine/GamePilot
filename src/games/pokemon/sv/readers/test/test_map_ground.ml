(* Sv_readers.Map_ground on committed reference maps: open sea on five maps
   is sea; land the sea's gray is easily confused with (roofs, a tree clump
   and a large flat one, a town plaza, the shore, a path) is land; a point off
   the map is neither; synthetic flat and striped fields. Each map point prints
   its square's mean and spread and the headroom to the nearest threshold that
   decides it. *)

open OUnit2
open Matchers
module G = Sv_readers.Map_ground

let read_file path = In_channel.with_open_bin path In_channel.input_all

let load name =
  match
    Sv_readers.Gray_pgm.decode
      (read_file ("../../assets/maps/" ^ name ^ ".pgm"))
  with
  | Ok m -> m
  | Error e -> assert_failure ("failed to load " ^ name ^ ".pgm: " ^ e)

let maps = Hashtbl.create 8

let map name =
  match Hashtbl.find_opt maps name with
  | Some m -> m
  | None ->
      let m = load name in
      Hashtbl.replace maps name m;
      m

(* How far the square is from changing its verdict: for sea, the nearest of
   the gray bounds and the spread bound; for land, the largest margin by which
   it misses one of them. *)
let headroom (sq : G.square) =
  let gray_in = Float.min (sq.mean -. G.sea_min_gray) (G.sea_max_gray -. sq.mean)
  and spread_in = G.sea_max_spread -. sq.spread in
  if G.is_sea sq then Float.min gray_in spread_in
  else Float.max (-.gray_in) (-.spread_in)

let check ~sea (name, what, x, y) =
  match G.square (map name) ~x ~y with
  | None -> assert_failure (Printf.sprintf "%s (%g, %g) off the map" name x y)
  | Some sq ->
      Printf.printf "%s %s (%g, %g): mean %.1f spread %.2f headroom %.1f\n" name
        what x y sq.mean sq.spread (headroom sq);
      assert_that (G.on_land (map name) ~x ~y) (equal_to (Some (not sea)))

let test_open_sea _ =
  List.iter (check ~sea:true)
    [
      ("poco_path", "sea east of the lighthouse", 700., 264.);
      ("poco_path", "sea south", 600., 400.);
      ("medali_montenevera", "the lake", 200., 600.);
      ("artazon_town", "sea east", 1288., 563.);
      ("porto_marinada_medali", "sea west", 171., 428.);
      ("levincia_south", "sea east", 1360., 330.);
    ]

let test_confusable_land _ =
  List.iter (check ~sea:false)
    [
      ("medali_montenevera", "a roof", 560., 1390.);
      ("medali_montenevera", "a tree clump", 1890., 1290.);
      ("medali_montenevera", "a large flat tree clump", 326., 1166.);
      ("asado_desert", "a town plaza", 1425., 552.);
      ("poco_path", "the shore", 465., 264.);
      ("poco_path", "the path inland", 240., 264.);
    ]

let test_off_the_map _ =
  let m = map "poco_path" in
  assert_that (G.on_land m ~x:(-1.) ~y:10.) (equal_to None);
  assert_that (G.on_land m ~x:10. ~y:453.) (equal_to None)

let field ~gray ~stripe : Sv_readers.Gray_pgm.t =
  let width = 20 and height = 20 in
  {
    width;
    height;
    pixels =
      String.init (width * height) (fun i ->
          Char.chr (if stripe && i mod 2 = 0 then gray + 30 else gray));
  }

let on_field f = G.on_land f ~x:10. ~y:10.

let test_flat_sea_gray_is_sea _ =
  assert_that (on_field (field ~gray:135 ~stripe:false)) (equal_to (Some false))

let test_light_or_varied_is_land _ =
  assert_that (on_field (field ~gray:180 ~stripe:false)) (equal_to (Some true));
  assert_that (on_field (field ~gray:120 ~stripe:true)) (equal_to (Some true))

let () =
  run_test_tt_main
    ("SV map ground"
    >::: [
           "open sea on five maps reads as sea" >:: test_open_sea;
           "roofs, trees, a plaza, the shore and a path read as land"
           >:: test_confusable_land;
           "off the map reads as neither" >:: test_off_the_map;
           "a flat field of the sea's gray is sea" >:: test_flat_sea_gray_is_sea;
           "a light or varied field is land" >:: test_light_or_varied_is_land;
         ])
