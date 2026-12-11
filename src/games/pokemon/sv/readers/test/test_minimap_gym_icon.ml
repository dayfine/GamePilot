(* Minimap_gym_icon on run frames (images/minimap-gym-icon with
   images/minimap-destination-marker's), redacted to the minimap. Seven show
   Glaseado's Gym icon: the 1080p failure.png of six 09.09 and 11.01 runs (the
   icon east, south-east and south-west of the player, 11 to 83 px away, the
   player's dot touching or on the portrait) and the destination marker's
   Glaseado plaza. The rest show none: an Ice and a Water Tera raid crystal on
   the minimap, a battle's opening flash, a 640-wide scene's flash, and eight
   minimaps with markers, the radar's cyan arc and no Gym. Each icon's centre
   and bearing are listed; a frame without may read nothing. Shifted as another
   capture card might show them (fixtures/gym-icon.shifted.probes.jsonl, named
   <shift>/frames/<frame>), every frame reads as itself. The headroom between
   the weakest badge read and the strongest other blob is printed. *)

open OUnit2
open Sv_readers

let read (probes : (string * Wire.probe_result) list) =
  Minimap_gym_icon.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

(* Each icon frame's portrait centre and bearing, degrees. *)
let icons =
  [
    ("glaseado-plaza", (1811.5, 902.5, 92.8));
    ("gym-east", (1786.5, 898.5, 89.4));
    ("gym-se-far", (1785.5, 964.5, 145.2));
    ("gym-se-near", (1758.5, 915.0, 130.9));
    ("gym-se-close", (1756.0, 917.5, 139.1));
    ("gym-sw-far", (1680.5, 957.0, 225.7));
    ("gym-sw-on-player", (1732.5, 906.5, 225.0));
  ]

let none =
  [
    "ice-tera-raid";
    "water-tera-raid";
    "battle-flash";
    "small-scene-flash";
    "objective-in-beam";
    "flag-in-beam";
    "flag-behind";
    "orange-ground";
    "small-flag-behind";
    "small-flag-in-beam";
    "small-objective-only";
    "small-pokemon-close";
  ]

(* A read centre this close to a listed one is that icon; a shifted copy's
   colours move its blob's edge by a pixel or two. *)
let near_px = 4.
let near_deg = 5.
let frames = fixture "gym-icon"
let shifted = fixture "gym-icon.shifted"
let shifts = 9
let listed = List.length icons + List.length none
let count_is n list _ = assert_equal ~printer:string_of_int n (List.length list)

let assert_reads path probes =
  let name = frame_name path in
  match (List.assoc_opt name icons, read probes) with
  | Some (x, y, deg), Some icon ->
      assert_bool
        (Printf.sprintf
           "%s: icon at (%.1f, %.1f) %.1f deg, read (%.1f, %.1f) %.1f deg" name
           x y deg icon.x icon.y icon.bearing_deg)
        (Float.abs (icon.x -. x) <= near_px
        && Float.abs (icon.y -. y) <= near_px
        && Float.abs (icon.bearing_deg -. deg) <= near_deg)
  | Some _, None -> assert_failure (name ^ ": no icon read")
  | None, Some icon ->
      assert_failure
        (Printf.sprintf "%s: an icon read at (%.0f, %.0f), score %.1f, is none"
           name icon.x icon.y icon.score)
  | None, None -> assert_bool (name ^ ": not listed") (List.mem name none)

let case (path, probes) = path >:: fun _ -> assert_reads path probes

let every_frame_listed _ =
  List.iter
    (fun (path, _) ->
      let name = frame_name path in
      assert_bool (name ^ ": not listed")
        (List.mem_assoc name icons || List.mem name none))
    frames

let distance_is_from_centre _ =
  match
    List.find_opt (fun (p, _) -> frame_name p = "gym-se-far") frames
    |> Option.map snd |> Option.map read
  with
  | Some (Some icon) ->
      let cx, cy = Minimap_gym_icon.centre in
      assert_equal ~printer:string_of_float
        (Float.round (Float.hypot (icon.x -. cx) (icon.y -. cy)))
        (Float.round icon.distance_px)
  | _ -> assert_failure "gym-se-far: no icon read"

let missing_probes _ = assert_equal None (read [])

let scores probes =
  List.filter_map
    (fun (b : Wire.Blob_find.blob) -> b.score)
    (Switch.Find_probe.read { seq = 1; t_ms = 0.; probes } Minimap_gym_icon.id)

(* The weakest badge read, and the strongest blob of any frame that is not the
   badge read. *)
let headroom_of set =
  List.fold_left
    (fun (weakest, strongest) (_, probes) ->
      let read_score =
        Option.map (fun i -> i.Minimap_gym_icon.score) (read probes)
      in
      let others =
        List.filter (fun s -> Some s <> read_score) (scores probes)
      in
      ( Option.fold ~none:weakest ~some:(Float.max weakest) read_score,
        List.fold_left Float.min strongest others ))
    (0., Float.infinity) set

let headroom _ =
  let print what set =
    let weakest, strongest = headroom_of set in
    Printf.printf
      "minimap gym icon (%s): weakest badge %.1f, strongest other %.1f, limit \
       %.0f\n"
      what weakest strongest Minimap_gym_icon.max_score
  in
  print "frames" frames;
  print "shifted" shifted

let () =
  run_test_tt_main
    ("SV minimap gym icon"
    >::: [
           "every frame listed" >:: count_is listed frames;
           "every frame has an expectation" >:: every_frame_listed;
           "every frame shifted 9 ways" >:: count_is (shifts * listed) shifted;
           "distance is from the minimap's centre" >:: distance_is_from_centre;
           "no probes, no icon" >:: missing_probes;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
