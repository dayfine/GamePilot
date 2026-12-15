(* Player_arrow and Radar_north on the same console captures
   (images/player-arrow, each redacted to the two probes' boxes): the arrow at
   13 angles, six of them 60 to 120 degrees off the camera, each frame
   labelled by eye with the camera's heading (from the N), the arrow's angle
   (on a 4x crop with 15-degree guides) and so the player's heading; two map
   icons, three Pokémon icons and a yellow icon lie near the dot, and on two
   frames an icon covers part of the N. Three frames read no arrow: the arrow
   under a "!" icon, a field with no minimap, the map app. Each frame's camera
   reads within 5 degrees of its label, its arrow within 8, and
   Player_arrow.heading_deg within 13 of the player's label, or each reads
   nothing as labelled; and each frame with its colours shifted as another
   capture card might show it (fixtures/player-arrow.shifted.probes.jsonl,
   regen_fixture.sh) never reads a wrong arrow: within 8 degrees of the
   frame's, or none. Also the blob rules on blobs made up around the
   minimap's centre, and the compass heading and gaps. *)

open OUnit2
open Matchers
open Sv_readers

let degrees = Float.pi /. 180.
let tolerance_deg = 8.
let fixture path = Image_probe_fixtures.read_image_probes path
let read probes = Player_arrow.read { seq = 1; t_ms = 0.; probes }
let frame_name path = Filename.remove_extension (Filename.basename path)

(* The angle's gap to [deg] degrees, either way round, in degrees. *)
let gap_deg deg a =
  let d = Float.rem ((a /. degrees) -. deg +. 540.) 360. -. 180. in
  Float.abs d

let angle_is deg got =
  assert_that
    (Option.map (gap_deg deg) got)
    (is_some_and (float_equal ~epsilon:tolerance_deg 0.))

(* Each frame's labels by eye, compass degrees clockwise from north: the
   camera's heading (from the N on the minimap's ring, 360 less its angle:
   [Covered] when a map icon lies over part of the N, which Radar_north then
   misses, and [No_n] with no minimap), the arrow's angle clockwise from the minimap's up,
   and the player's heading (the camera's plus the arrow's). Six face 60 to
   120 degrees off the camera. *)
type camera = Reads of float | Covered of float | No_n
type labels = { camera : camera; arrow : float option; player : float option }

let facing camera arrow =
  {
    camera = Reads camera;
    arrow = Some arrow;
    player = Some (Float.rem (camera +. arrow) 360.);
  }

let expected =
  [
    ("arrow-000-catch-tutorial", facing 348. 0.);
    ("arrow-000-orthworm-pit", facing 127. 0.);
    ( "arrow-035-south-road",
      { camera = Covered 215.; arrow = Some 35.; player = None } );
    ("arrow-045-pokemon-icon", facing 160. 45.);
    ("arrow-065-los-platos", facing 337. 65.);
    ("arrow-075-pokemon-icons", facing 140. 75.);
    ( "arrow-090-on-gym-icon",
      { camera = Covered 19.; arrow = Some 90.; player = None } );
    ("arrow-110-back-to-rim", facing 117. 110.);
    ("arrow-160-pokemon-icons", facing 78. 160.);
    ("arrow-180-on-icon", facing 17. 180.);
    ("arrow-180-yellow-icon", facing 59. 180.);
    ("arrow-280-catch-tutorial", facing 59. 280.);
    ("arrow-295-lake-shore", facing 328. 295.);
    ("arrow-330-west-province", facing 269. 330.);
    ( "none-hidden-under-icon",
      { camera = Reads 184.; arrow = None; player = None } );
    ("none-map-app", { camera = No_n; arrow = None; player = None });
    ("none-no-minimap-flowers", { camera = No_n; arrow = None; player = None });
  ]

let camera_tolerance_deg = 5.
let player_tolerance_deg = camera_tolerance_deg +. tolerance_deg
let frames = fixture "fixtures/player-arrow.probes.jsonl"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let camera_heading probes =
  Option.map
    (fun n -> Float.rem ((2. *. Float.pi) -. n) (2. *. Float.pi))
    (Radar_north.read (measurements probes))

let player_heading probes =
  match (Radar_north.read (measurements probes), read probes) with
  | Some north, Some arrow ->
      Some (Player_arrow.heading_deg ~north ~arrow *. degrees)
  | _ -> None

let within ~tolerance label got =
  match label with
  | Some d ->
      assert_that
        (Option.map (gap_deg d) got)
        (is_some_and (float_equal ~epsilon:tolerance 0.))
  | None -> assert_that got is_none

let show = function
  | Some a -> Printf.sprintf "%5.1f" (a /. degrees)
  | None -> " none"

let show_label = function Some d -> Printf.sprintf "%5.0f" d | None -> " none"
let camera_read = function Reads d -> Some d | Covered _ | No_n -> None

let show_camera = function
  | Reads d -> show_label (Some d)
  | Covered d -> Printf.sprintf "%3.0f c" d
  | No_n -> show_label None

let frame_case (name, l) =
  name >:: fun _ ->
  match List.find_opt (fun (p, _) -> frame_name p = name) frames with
  | None -> assert_failure ("no frame " ^ name)
  | Some (_, probes) ->
      let cam = camera_heading probes
      and arrow = read probes
      and player = player_heading probes in
      Printf.printf "%-26s camera %s/%s arrow %s/%s player %s/%s\n" name
        (show_camera l.camera) (show cam) (show_label l.arrow) (show arrow)
        (show_label l.player) (show player);
      within ~tolerance:camera_tolerance_deg (camera_read l.camera) cam;
      within ~tolerance:tolerance_deg l.arrow arrow;
      within ~tolerance:player_tolerance_deg l.player player

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let shifted_case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path in
  match List.find_opt (fun (p, _) -> frame_name p = name) frames with
  | None -> assert_failure ("no original for " ^ path)
  | Some (_, original) -> (
      match (read original, read probes) with
      | _, None -> ()
      | Some a, Some b ->
          assert_that
            (gap_deg (a /. degrees) b)
            (float_equal ~epsilon:tolerance_deg 0.)
      | None, Some _ -> assert_failure "a shifted frame read an arrow")

let shifted = fixture "fixtures/player-arrow.shifted.probes.jsonl"

(* Shifted frames with an arrow that read none: a miss is allowed, but at most
   one frame in five (brightness times 1.1 drops the arrow's greenest pixels
   past 235). *)
let few_misses _ =
  let missed =
    List.filter
      (fun (path, probes) ->
        let name = frame_name path in
        String.length name > 5
        && String.sub name 0 5 = "arrow"
        && Option.is_none (read probes))
      shifted
  in
  let arrows =
    List.filter
      (fun (path, _) ->
        let n = frame_name path in
        String.length n > 5 && String.sub n 0 5 = "arrow")
      shifted
  in
  assert_that
    (List.length missed * 5 <= List.length arrows)
    (equal_to ~printer:string_of_bool true)

(* The headroom: for each shift, the arrow frames that read and the largest
   gap to their labels. *)
let label name = Option.bind (List.assoc_opt name expected) (fun l -> l.arrow)

let headroom _ =
  let all =
    List.map (fun (p, m) -> ("unshifted", p, m)) frames
    @ List.map (fun (p, m) -> (Filename.dirname p, p, m)) shifted
  in
  let shifts = List.sort_uniq compare (List.map (fun (s, _, _) -> s) all) in
  List.iter
    (fun s ->
      let gaps =
        List.filter_map
          (fun (shift, path, probes) ->
            match label (frame_name path) with
            | Some deg when shift = s ->
                Some (Option.map (gap_deg deg) (read probes))
            | _ -> None)
          all
      in
      let read_gaps = List.filter_map Fun.id gaps in
      Printf.printf "player arrow %s: %d/%d read, gap to label <= %.1f deg\n" s
        (List.length read_gaps) (List.length gaps)
        (List.fold_left Float.max 0. read_gaps))
    shifts

let centre_x = 1739.2
let centre_y = 899.4

let blob ~cx ~cy ~side ~fill : Wire.Blob_find.blob =
  {
    filter = 0;
    x = cx -. (side /. 2.);
    y = cy -. (side /. 2.);
    w = side;
    h = side;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let dot = blob ~cx:centre_x ~cy:centre_y ~side:23. ~fill:0.75

(* An arrow 12 px wide, 23.5 px out at [deg] clockwise from up. *)
let arrow_at deg =
  let r = 23.5 and a = deg *. degrees in
  blob
    ~cx:(centre_x +. (r *. Float.sin a))
    ~cy:(centre_y -. (r *. Float.cos a))
    ~side:12. ~fill:0.5

let quadrant deg =
  Printf.sprintf "an arrow at %.0f degrees" deg >:: fun _ ->
  angle_is deg (Player_arrow.arrow_angle_of_blobs [ dot; arrow_at deg ])

let no_dot _ =
  assert_that (Player_arrow.arrow_angle_of_blobs [ arrow_at 90. ]) is_none

let two_arrows _ =
  assert_that
    (Player_arrow.arrow_angle_of_blobs [ dot; arrow_at 90.; arrow_at 200. ])
    is_none

let off_ring _ =
  let a = arrow_at 90. in
  assert_that
    (Player_arrow.arrow_angle_of_blobs [ dot; { a with x = a.x +. 8. } ])
    is_none

(* The N at 90 degrees: the camera faces 270 (west). *)
let north = 90. *. degrees

let heading _ =
  assert_that
    (Player_arrow.heading_deg ~north ~arrow:(45. *. degrees))
    (float_equal ~epsilon:1e-9 315.);
  assert_that
    (Player_arrow.heading_deg ~north:0. ~arrow:0.)
    (float_equal ~epsilon:1e-9 0.)

let gaps _ =
  let g =
    Player_arrow.facing_gap ~north ~arrow:(300. *. degrees) ~target_deg:270.
  in
  assert_that g.off_camera_deg (float_equal ~epsilon:1e-9 (-60.));
  assert_that g.off_target_deg (float_equal ~epsilon:1e-9 (-60.));
  let g = Player_arrow.facing_gap ~north ~arrow:0. ~target_deg:90. in
  assert_that g.off_camera_deg (float_equal ~epsilon:1e-9 0.);
  assert_that g.off_target_deg (float_equal ~epsilon:1e-9 180.)

let () =
  run_test_tt_main
    ("Player_arrow"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "shifted frames rarely miss" >:: few_misses;
           "headroom" >:: headroom;
         ]
         @ List.map frame_case expected
         @ List.map quadrant [ 0.; 45.; 135.; 225.; 315. ]
         @ [
             "no dot" >:: no_dot;
             "two arrows" >:: two_arrows;
             "a blob off the ring" >:: off_ring;
             "heading" >:: heading;
             "gaps" >:: gaps;
           ]
         @ List.map shifted_case shifted)
