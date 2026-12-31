(* Sv_readers.Beyond_grass on real pictures of a rock wall and of a river beyond
   the grass, near and far, in the sun and in shade, of lawns with neither, and
   of riverbeds with grass across them or none;
   then on each with its colours shifted nine ways; and strip by strip. *)
open OUnit2
open Matchers
open Sv_readers

type sight = {
  rock : float option;  (** where it ends on the left, in degrees *)
  bed : float option;  (** its middle *)
  grass : float option;  (** past other ground: its middle *)
}

let expected =
  [
    ("wall-across", { rock = Some (-31.4); bed = None; grass = Some 9.7 });
    (* The river's far strip on the left is too narrow to count. *)
    ( "wall-corner-by-river",
      { rock = Some 8.7; bed = None; grass = Some (-25.5) } );
    ( "wall-far-right",
      { rock = Some 18.9; bed = Some (-15.9); grass = Some (-31.4) } );
    (* Wrong: the waterfall's foot counts with the river, which is further left.
    *)
    ("wall-over-slope", { rock = Some (-2.2); bed = Some (-11.8); grass = None });
    (* The river in view on the left does not count. *)
    ( "wall-behind-braviaries",
      { rock = Some (-8.7); bed = None; grass = Some (-28.9) } );
    (* A Venomoth hovers before the wall, over its foot or the lawn below it; the
       wall goes on left of it. Wrong: its pale violet wings read as a river. *)
    ( "wall-behind-venomoth",
      { rock = Some (-14.9); bed = Some 11.8; grass = Some (-31.4) } );
    ( "wall-behind-venomoth-near",
      { rock = Some (-12.9); bed = Some 5.4; grass = Some (-20.9) } );
    ( "wall-behind-venomoth-at-hand",
      { rock = Some (-12.9); bed = Some 9.7; grass = Some (-22.7) } );
    ( "grass-in-shade-subtitles",
      { rock = Some 24.6; bed = Some (-1.1); grass = Some (-25.5) } );
    ( "venomoth-before-shaded-rock",
      { rock = Some 12.9; bed = Some (-1.1); grass = Some (-2.2) } );
    (* The river is left of the player; the waterfall reads as its bed. *)
    ( "girafarig-downhill",
      { rock = Some 14.9; bed = Some 9.7; grass = Some (-23.7) } );
    (* Wrong: a Venomoth stands before the wall. The wall's end is read there, and
       its pale violet wing as a river. *)
    ("slope-in-shade", { rock = Some 20.9; bed = Some 15.9; grass = Some 20.9 });
    ( "river-below-lawn",
      { rock = None; bed = Some (-7.6); grass = Some (-19.9) } );
    ("river-close", { rock = None; bed = Some (-9.7); grass = Some (-22.7) });
    ( "none-white-flowers",
      { rock = None; bed = Some (-13.9); grass = Some (-23.7) } );
    (* A sunlit boulder is left or ahead, the river right of it. The cliff over
       the trees counts too and pulls most of these to the left. *)
    ( "river-right-of-boulder-far",
      { rock = None; bed = Some 25.5; grass = Some 1.1 } );
    ( "river-right-of-boulder",
      { rock = None; bed = Some 19.9; grass = Some 6.5 } );
    ( "river-right-of-boulder-ahead",
      { rock = None; bed = Some 15.9; grass = Some 1.1 } );
    ( "river-right-of-boulder-near",
      { rock = None; bed = Some 19.9; grass = Some 13.9 } );
    (* Wrong: this is that cliff; the river is near 31 degrees. *)
    ( "river-right-of-boulder-close",
      { rock = None; bed = Some 15.9; grass = Some 19.9 } );
    ( "river-right-of-boulder-at-hand",
      { rock = None; bed = Some 21.8; grass = Some 9.7 } );
    (* The wall is on the left. *)
    ("rock-wall-ahead", { rock = None; bed = None; grass = Some 27.2 });
    ("sunlit-meadow-open", { rock = None; bed = None; grass = None });
    (* Wrong: pale cliffs, and no river. *)
    ( "far-from-riverbank",
      { rock = Some 2.2; bed = Some (-21.8); grass = Some (-5.4) } );
    ("open-meadow", { rock = None; bed = None; grass = Some (-25.5) });
    (* Wrong: the river fills the view, and what grass there is lies below the
       strips, so it reads as rock all across. *)
    ("river-ahead", { rock = Some (-37.3); bed = None; grass = None });
    (* On a riverbed, the grass bank across it in view. *)
    ("bank-across", { rock = Some 31.4; bed = Some 19.9; grass = Some 0.0 });
    ( "bank-left-at-hand",
      { rock = Some (-22.7); bed = None; grass = Some (-22.7) } );
    ("bank-left-near", { rock = Some (-6.5); bed = None; grass = Some (-25.5) });
    ( "bank-left-of-spur",
      { rock = Some (-10.8); bed = None; grass = Some (-12.9) } );
    ( "bank-over-rock-lip",
      { rock = Some (-20.9); bed = None; grass = Some (-19.9) } );
    ("bank-far-left", { rock = Some (-37.3); bed = None; grass = Some (-30.6) });
    (* Wrong: a friend's green backpack on the right is wider than what shows of the bank on the left. *)
    ( "bank-far-left-friend-right",
      { rock = Some (-37.3); bed = None; grass = Some 33.7 } );
    (* On a riverbed, no bank in view: the camera is low, or a cliff fills it. *)
    ("riverbed-camera-low", { rock = Some (-31.4); bed = None; grass = None });
    ("riverbed-charmander", { rock = Some (-14.9); bed = None; grass = None });
    ("riverbed-against-cliff", { rock = Some (-37.3); bed = None; grass = None });
    (* A green backpack right before the camera. *)
    ("riverbed-friend-ahead", { rock = Some (-6.5); bed = None; grass = None });
  ]

let shifts = 9

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "beyond-grass"
let shifted = fixture "beyond-grass.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let sight (path, _) = List.assoc (name_of path) expected
let read probes = Beyond_grass.read { seq = 1; t_ms = 0.; probes }
let rock probes = Option.bind (read probes) Beyond_grass.rock_on_the_right
let bed probes = Option.bind (read probes) Beyond_grass.riverbed
let grass_past probes = Option.bind (read probes) Beyond_grass.grass_beyond

let is_at ?(within = 0.1) = function
  | None -> is_none
  | Some degrees -> is_some_and (float_equal ~epsilon:within degrees)

let test_picture p =
  fst p >:: fun _ ->
  assert_that (rock (snd p)) (is_at (sight p).rock);
  assert_that (bed (snd p)) (is_at (sight p).bed);
  assert_that (grass_past (snd p)) (is_at (sight p).grass)

let test_every_picture _ =
  let n = List.length expected in
  assert_that (List.length pictures) (equal_to n);
  assert_that (List.length shifted) (equal_to (shifts * n))

(* Shifted colours can hide a strip or two of the rock, or light it. *)
let steady_within = 10.

let kept wanted seen =
  let shown =
    List.filter_map
      (fun p -> Option.map (fun at -> (at, seen (snd p))) (wanted (sight p)))
      shifted
  in
  let near (at, seen) =
    Option.fold ~none:false
      ~some:(fun seen -> Float.abs (seen -. at) <= steady_within)
      seen
  in
  (List.length (List.filter near shown), List.length shown)

let rock_kept = kept (fun s -> s.rock) rock
let bed_kept = kept (fun s -> s.bed) bed
let least_rock_kept = 100
let least_bed_kept = 140
let grass_kept = kept (fun s -> s.grass) grass_past
let least_grass_kept = 235

let test_steady _ =
  assert_that (fst rock_kept) (ge (module Int_ord) least_rock_kept);
  assert_that (fst bed_kept) (ge (module Int_ord) least_bed_kept);
  assert_that (fst grass_kept) (ge (module Int_ord) least_grass_kept)

let strips = 40
let grass_top = 300.

let blob filter ?(fill = 1.) y h : Wire.Blob_find.blob =
  {
    filter;
    x = 0.;
    y;
    w = 48.;
    h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let grass = blob 0 grass_top 460.
let over_grass ?fill filter = [ grass; blob ?fill filter 0. grass_top ]
let rock_strip = over_grass 1
let bed_strip = over_grass 3

(* Strips as given, from the picture's left; plain grass elsewhere. *)
let made_up given =
  List.init strips (fun i ->
      let blobs = Option.value (List.assoc_opt i given) ~default:[ grass ] in
      ("sv.beyond_grass." ^ string_of_int i, Wire.Find { blobs }))

let from_to a b blobs = List.init (b - a + 1) (fun i -> (a + i, blobs))

(* Where a strip's left side lies: strip 20 begins at the picture's middle. *)
let side strip = Some (Sv_rules.Camera_focal.degrees_right (strip *. 48.))

let test_degrees _ =
  let at = Sv_rules.Camera_focal.degrees_right in
  assert_that (at 960.) (float_equal ~epsilon:0.001 0.);
  assert_that (at (960. +. 1260.)) (float_equal ~epsilon:0.001 45.);
  assert_that (at (960. -. 1260.)) (float_equal ~epsilon:0.001 (-45.))

let test_rock_followed _ =
  let ends given at = assert_that (rock (made_up given)) (is_at at) in
  ends (from_to 25 39 rock_strip) (side 25.);
  ends (from_to 25 39 (over_grass 2)) (side 25.);
  ends (from_to 25 39 []) (side 25.);
  (* Two strips without rock are a gap, three an end. *)
  ends (from_to 25 30 rock_strip @ from_to 33 39 rock_strip) (side 25.);
  ends (from_to 25 30 rock_strip @ from_to 34 39 rock_strip) (side 34.);
  (* Three of the last five strips. *)
  ends (from_to 35 37 rock_strip) (side 35.);
  ends (from_to 34 36 rock_strip) None;
  ends (from_to 0 30 rock_strip) None;
  ends (from_to 25 39 bed_strip) None

(* A Pokémon's feet are this much lower than the grass's end behind it. *)
let hidden = [ blob 0 (grass_top +. 80.) 380. ]
let rock_down_to top = [ blob 0 top (760. -. top); blob 1 0. top ]

let test_rock_behind_a_pokemon _ =
  let ends ?(past = rock_strip) ?(hides = hidden) at =
    let given =
      from_to 15 20 past @ from_to 21 30 hides @ from_to 31 39 rock_strip
    in
    assert_that (rock (made_up given)) (is_at (side at))
  in
  ends 15.;
  ends 15. ~past:(rock_down_to (grass_top +. 25.));
  ends 15. ~past:(rock_down_to (grass_top -. 25.));
  (* Past it the grass ends elsewhere, or shows no rock. *)
  ends 31. ~past:(rock_down_to (grass_top +. 35.));
  ends 31. ~past:(rock_down_to (grass_top -. 35.));
  ends 31. ~past:[];
  ends 31. ~past:bed_strip;
  (* Near rock at the edge hides the grass: there is no height to go by. *)
  let near = from_to 15 20 [] @ from_to 21 30 hidden @ from_to 31 39 [] in
  assert_that (rock (made_up near)) (is_at (side 31.));
  let far_rock = from_to 2 4 (rock_down_to 20.) @ from_to 31 39 [] in
  assert_that (rock (made_up far_rock)) (is_at (side 31.));
  (* Not low enough for a Pokémon's feet. *)
  ends 31. ~hides:[ blob 0 (grass_top +. 55.) 405. ]

let test_bed_middle _ =
  let middle given at = assert_that (bed (made_up given)) (is_at at) in
  middle (from_to 10 14 bed_strip) (side 12.5);
  (* The strip in the middle of them, however far the others lie. *)
  middle (from_to 10 12 bed_strip @ from_to 30 31 bed_strip) (side 12.5);
  middle (from_to 10 13 bed_strip) (side 12.5);
  middle (from_to 10 12 bed_strip) None;
  middle (from_to 10 14 rock_strip) None

(* A far bank: grass that ends well above the player's waist. *)
let bank ?(rows = 60.) ?(ends = 400.) () = [ blob 0 (ends -. rows) rows ]

let test_grass_past_other_ground _ =
  let middle ?(rest = []) given at =
    let elsewhere =
      List.filter
        (fun (i, _) -> not (List.mem_assoc i given))
        (from_to 0 39 rest)
    in
    let read = read (made_up (given @ elsewhere)) in
    assert_that (Option.bind read Beyond_grass.grass_beyond) (is_at at)
  in
  middle (from_to 4 9 (bank ())) (side 7.);
  (* The widest patch. *)
  middle (from_to 4 9 (bank ()) @ from_to 20 23 (bank ())) (side 7.);
  middle (from_to 4 6 (bank ())) (side 5.5);
  middle (from_to 4 5 (bank ())) None;
  middle (from_to 4 9 (bank ~rows:15. ())) None;
  (* The lawn that reaches the player. *)
  middle ~rest:[ grass ] [] None;
  middle (from_to 4 9 (bank ~ends:725. ())) None;
  (* A green backpack at the player's side. *)
  middle (from_to 4 9 (bank ~rows:150. ~ends:600. ())) None;
  (* A bank past a lawn with other ground between. *)
  middle (from_to 4 9 (bank () @ [ blob 0 600. 160. ])) (side 7.)

let test_right_above_the_grass _ =
  let all blobs = from_to 30 39 blobs in
  let is_rock blobs =
    assert_that (rock (made_up (all blobs))) (is_at (side 30.))
  in
  let is_no_rock blobs = assert_that (rock (made_up (all blobs))) is_none in
  is_rock (over_grass ~fill:0.45 1);
  is_no_rock (over_grass ~fill:0.35 1);
  (* Both rock colours together. *)
  is_rock (over_grass ~fill:0.25 1 @ [ blob 2 ~fill:0.25 0. grass_top ]);
  (* It ends 25 rows above the grass, or stands lower than the grass begins. *)
  is_no_rock [ grass; blob 1 0. (grass_top -. 25.) ];
  is_no_rock [ grass; blob 1 grass_top 200. ];
  (* Grass on a ledge above does not count; the largest patch does. *)
  is_rock (blob 0 20. 50. :: over_grass 1);
  is_rock (blob 0 ~fill:0.2 0. 700. :: over_grass 1);
  (* The grass reaches the picture's top. *)
  is_no_rock [ blob 0 6. 700.; blob 1 0. 6. ];
  is_rock [ blob 0 7. 700.; blob 1 0. 7. ]

let test_missing_strip _ =
  assert_bool "all there" (Option.is_some (read (made_up [])));
  assert_bool "one missing" (Option.is_none (read (List.tl (made_up []))))

let print_headroom () =
  let line what (kept, all) held =
    Printf.printf
      "beyond-grass: with shifted colours the %s stays within %.0f degrees in \
       %d of %d pictures (%d held)\n\
       %!"
      what steady_within kept all held
  in
  line "rock's end" rock_kept least_rock_kept;
  line "riverbed's middle" bed_kept least_bed_kept;
  line "middle of the grass past other ground" grass_kept least_grass_kept

let () =
  print_headroom ();
  run_test_tt_main
    ("sv beyond_grass"
    >::: [
           "every picture is there" >:: test_every_picture;
           "pictures" >::: List.map test_picture pictures;
           "most readings stay in shifted colours" >:: test_steady;
           "columns to degrees" >:: test_degrees;
           "rock is followed from the right edge" >:: test_rock_followed;
           "rock is followed behind a Pokémon" >:: test_rock_behind_a_pokemon;
           "the riverbed's middle" >:: test_bed_middle;
           "grass past other ground" >:: test_grass_past_other_ground;
           "what stands right above the grass" >:: test_right_above_the_grass;
           "every strip is needed" >:: test_missing_strip;
         ])
