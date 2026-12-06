(* Sv_readers.Map_position on map windows cut from the map-capture tool's tiles
   (dev/maps/sv_map_capture.py; 1080p, fixed view, closest zoom):

   - asado_c3_r3: the Asado Desert grid's tile c3 r3 (tile_024_c3_r3.png);
     asado_ref is the Asado Desert reference map that grid was stitched into,
     its (427, 436) to (1075, 738). The tile is one of the map's own.
   - west_one_c3_r3: a West Province (Area One) grid's tile c3 r3
     (w1/tile_020_c3_r3.png); west_one_ref is a later capture's map of the
     same place (w1b), its (810, 679) to (1458, 981). The tile is not one of
     that map's.

   Each window is Map_position.box of the tile in gray (OpenCV BGR2GRAY),
   shrunk by 0.462 with OpenCV's INTER_AREA; in its reference crop, OpenCV's
   masked matchTemplate puts it at (40, 40), so the player reads at (40, 40)
   plus the cursor's offset (258.26, 105.80). *)

open OUnit2
open Sv_readers

let read_file path = In_channel.with_open_bin path In_channel.input_all

let pgm name =
  match Gray_pgm.decode (read_file ("fixtures/map_position/" ^ name)) with
  | Ok p -> p
  | Error e -> assert_failure (name ^ ": " ^ e)

let reference name =
  match
    Minimap_position.of_pgm (read_file ("fixtures/map_position/" ^ name))
  with
  | Ok r -> r
  | Error e -> assert_failure (name ^ ": " ^ e)

let expected : Minimap_position.point = { x = 298.26; y = 145.80 }

(* A hint off the place by (25, -20), searched 40 px about. *)
let around : Minimap_position.point * float =
  ({ x = expected.x +. 25.; y = expected.y -. 20. }, 40.)

let gap (a : Minimap_position.point) (b : Minimap_position.point) =
  Float.hypot (a.x -. b.x) (a.y -. b.y)

let assert_at ~label (m : Minimap_position.match_result option) =
  match m with
  | None -> assert_failure (label ^ ": no match")
  | Some { point; score } ->
      Printf.printf "map_position %s: (%.1f, %.1f) at %.3f (min %.2f)\n" label
        point.x point.y score Map_position.min_score;
      assert_bool
        (Printf.sprintf "%s: (%.1f, %.1f) at %.3f" label point.x point.y score)
        (gap point expected <= 2. && score >= Map_position.min_score)

let test_own_map _ =
  assert_at ~label:"asado"
    (Map_position.locate ~around
       (reference "asado_ref.pgm")
       (pgm "asado_c3_r3.pgm"))

let test_another_capture _ =
  assert_at ~label:"west one"
    (Map_position.locate ~around
       (reference "west_one_ref.pgm")
       (pgm "west_one_c3_r3.pgm"))

let test_another_place_does_not_read _ =
  match
    Map_position.locate ~around
      (reference "asado_ref.pgm")
      (pgm "west_one_c3_r3.pgm")
  with
  | Some { score; _ } ->
      Printf.printf "map_position wrong place: %.3f (min %.2f)\n" score
        Map_position.min_score;
      assert_bool
        (Printf.sprintf "score %.3f" score)
        (score < Map_position.min_score)
  | None -> ()

(* Each pixel through [f], clipped to a byte. *)
let mapped (p : Gray_pgm.t) f : Gray_pgm.t =
  let pixels =
    String.mapi
      (fun i c ->
        let v = f i (float_of_int (Char.code c)) in
        Char.chr (max 0 (min 255 (int_of_float (Float.round v)))))
      p.pixels
  in
  { p with pixels }

(* Deterministic noise in [-8, 8]. *)
let noise i = float_of_int (((i * 7919) + 13) mod 17) -. 8.

let perturbations =
  [
    ("gain 0.9", fun _ v -> v *. 0.9);
    ("gain 1.1", fun _ v -> v *. 1.1);
    ("offset +12", fun _ v -> v +. 12.);
    ("offset -12", fun _ v -> v -. 12.);
    ("10% to grey", fun _ v -> v +. ((128. -. v) *. 0.1));
    ("noise 8", fun i v -> v +. noise i);
  ]

let test_perturbed _ =
  let r = reference "asado_ref.pgm" and w = pgm "asado_c3_r3.pgm" in
  List.iter
    (fun (label, f) ->
      assert_at ~label:("asado " ^ label)
        (Map_position.locate ~around r (mapped w f)))
    perturbations

(* The native window: each shrunk pixel spread back over the native pixels it
   covers (nearest), so the probe's path shrinks it again. *)
let native_of (w : Gray_pgm.t) =
  let nw = Map_position.box.w and nh = Map_position.box.h in
  let at x y =
    let sx =
      min (w.width - 1) (int_of_float (float_of_int x *. Map_position.scale))
    in
    let sy =
      min (w.height - 1) (int_of_float (float_of_int y *. Map_position.scale))
    in
    w.pixels.[(sy * w.width) + sx]
  in
  String.init (nw * nh) (fun i -> at (i mod nw) (i / nw))

let measurements pixels : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ( Map_position.id,
          Wire.Gray_pixels
            { width = Map_position.box.w; height = Map_position.box.h; pixels }
        );
      ];
  }

let test_read_from_probe _ =
  let m = measurements (native_of (pgm "asado_c3_r3.pgm")) in
  match Map_position.read ~around (reference "asado_ref.pgm") m with
  | Some p ->
      assert_bool (Printf.sprintf "(%.1f, %.1f)" p.x p.y) (gap p expected <= 2.)
  | None -> assert_failure "no read from the probe"

let test_wrong_size_does_not_read _ =
  let m : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        [
          ( Map_position.id,
            Wire.Gray_pixels { width = 2; height = 2; pixels = "abcd" } );
        ];
    }
  in
  assert_equal None (Map_position.read ~around (reference "asado_ref.pgm") m)

let test_shrink_sizes_and_means _ =
  let flat : Gray_pgm.t =
    { width = 1230; height = 480; pixels = String.make (1230 * 480) 'd' }
  in
  let s = Map_position.shrink flat in
  assert_equal (568, 222) (s.width, s.height);
  assert_bool "flat stays flat" (String.for_all (fun c -> c = 'd') s.pixels)

let () =
  run_test_tt_main
    ("map_position"
    >::: [
           "own map" >:: test_own_map;
           "another capture" >:: test_another_capture;
           "another place does not read" >:: test_another_place_does_not_read;
           "perturbed" >:: test_perturbed;
           "read from the probe" >:: test_read_from_probe;
           "wrong size does not read" >:: test_wrong_size_does_not_read;
           "shrink" >:: test_shrink_sizes_and_means;
         ])
