(* A plan's walk by a route's places (Sv_walk.Live_place_route), played through
   the live race on a scripted daemon ({!Scripted_meadow}) that searches made-up
   maps: every 300 ms it takes a picture, and tells 200 ms later where each map
   puts the camera. *)

open OUnit2
open Matchers
open Scripted_meadow
module Way = Sv_walk.Place_way
module Files = Sv_walk.Point_map_files
module Room = Sv_nav.Ground_room

let above = gt (module Float_ord)
let below = lt (module Float_ord)
let tilt = 24.
let pose x y : Sv_nav.Goal_walk.pose = { x; y; heading = 0. }

(* A map each second ahead, from 3 behind the start to 40 ahead. *)
let maps : Files.t =
  let map i : Files.map =
    let ahead = float_of_int (i - 3) in
    let name = Printf.sprintf "m%d" i in
    {
      place = { name; stand = { player = pose 0. ahead; tilt } };
      source = "made up";
      points = name;
      descriptors = name;
    }
  in
  { focal = 0.65625; maps = List.init 44 map }

(* Where the map's own axes have the meadow's camera now. *)
let hit m name : Wire.Camera_place.hit option =
  let tilt = m.tilt in
  let map = List.find (fun (f : Files.map) -> f.place.name = name) maps.maps in
  let { Sv_nav.Point_map_place.player = from; tilt = map_tilt } =
    map.place.stand
  in
  let behind tilt = Sv_nav.Point_map_place.camera_behind ~tilt in
  let yaw = Sv_walk.Overworld_camera.radians m.camera_deg in
  Some
    {
      camera =
        {
          x = m.player.east -. from.x -. (behind tilt *. sin yaw);
          y = 0.;
          z =
            m.player.north -. from.y +. behind map_tilt
            -. (behind tilt *. cos yaw);
          yaw = m.camera_deg;
          tilt;
        };
      inliers = 100;
      matched = 50;
      rival = 5;
      roll = 0.;
      sd = { x = 0.; y = 0.; z = 0.; yaw = 0.; tilt = 0. };
    }

let every_ms = 300.
let takes_ms = 200.

(* Nothing is told of a picture of a battle, or of one [shows] is not asked for
   as it looks down at grass. *)
let searching ?(shows = fun _ -> true) ?(reach = infinity) () =
  let looking = ref None and told = ref (Wire.Other `Null) in
  let asked = ref [] in
  let near m name =
    let map =
      List.find (fun (f : Files.map) -> f.place.name = name) maps.maps
    in
    let { Sv_nav.Point_map_place.player = from; _ } = map.place.stand in
    apart m.player { north = from.y; east = from.x } <= reach
  in
  let hit m name = if near m name then hit m name else None in
  fun m (p : Wire.probe_spec) ->
    let maps = (Option.get p.camera_place).maps in
    let look () =
      let hits =
        List.map
          (if m.menu || m.gone || not (shows m) then fun _ -> None else hit m)
          maps
      in
      let seen : Wire.Camera_place.t =
        { seq = m.frames; t_ms = m.t_ms; hits }
      in
      looking := Some (m.t_ms, seen)
    in
    if maps <> !asked then (
      asked := maps;
      looking := None;
      told := Wire.Other `Null);
    (match !looking with
    | None -> look ()
    | Some (at, _) when m.t_ms -. at >= every_ms -> look ()
    | Some (at, seen) when m.t_ms -. at >= takes_ms ->
        told := Wire.Camera_place seen
    | Some _ -> ());
    !told

let to_a_scene : Way.route =
  {
    from = pose 0. 0.;
    places = [ { x = 0.; y = 10. }; { x = 5.; y = 25. } ];
    ground = Room.open_ground;
    unplaced_ms = 6_000.;
  }

let routes = [ ("over-the-hill", to_a_scene) ]

let walks ?(maps = Some maps) ?(routes = routes) m =
  walks_route ~maps ~routes m "over-the-hill"

(* A scene that starts by itself around the route's last place. *)
let scene m =
  if apart m.player { north = 25.; east = 5. } < 1. then m.talk <- true

let beside east each_frame =
  let m = make ~search:(searching ()) each_frame in
  m.player <- { m.player with east };
  m

(* 2 to the right of where the walk takes it to be: by the count alone it would
   pass the scene there. *)
let test_places_lead_it _ =
  let m = beside 2. scene in
  assert_that (walks m) is_ok;
  assert_that (let_go_ms m) is_empty;
  assert_that m.t_ms (below 32_000.)

(* The flee sets the player down behind and to the left, not where counted. *)
let test_places_lead_it_after_a_flee _ =
  let fled = ref false in
  let m =
    beside 1. (fun m ->
        opens_a_battle ~at:8_000. m;
        if (not !fled) && m.t_ms > 12_950. && not m.menu then (
          fled := true;
          m.player <- { north = m.player.north -. 2.; east = -1.5 });
        scene m)
  in
  assert_that (walks m) is_ok;
  assert_that !fled (equal_to true);
  let after = List.filter (fun ms -> ms > 14_000.) (let_go_ms m) in
  assert_that after is_empty

(* The scene fades the picture out first: its box comes 3 s later. *)
let test_a_scene_that_fades_out _ =
  let gone_ms = ref infinity in
  let m =
    beside 0. (fun m ->
        if (not m.gone) && apart m.player { north = 25.; east = 5. } < 1. then (
          gone_ms := m.t_ms;
          m.gone <- true);
        if m.t_ms > !gone_ms +. 3_000. then m.talk <- true)
  in
  assert_that (walks m) is_ok;
  assert_that m.t_ms (all_of [ above (!gone_ms +. 3_000.); below 40_000. ])

let fails_for code m ?maps () =
  assert_that (walks ?maps m) (is_error_and_holds (contains_substring code))

let test_a_talk_far_from_the_end _ =
  let talks m = if m.t_ms >= 6_000. then m.talk <- true in
  fails_for "talk_off_route" (beside 0. talks) ()

let runs_no_stick m =
  assert_that (List.filter (fun p -> snd p.left > 0.) m.played) is_empty

let test_no_maps _ =
  let m = beside 0. ignore in
  fails_for "no_place_maps" m ~maps:None ();
  runs_no_stick m

let test_no_such_route _ =
  let m = beside 0. ignore in
  assert_that
    (walks_route ~maps:(Some maps) ~routes m "another")
    (is_error_and_holds (contains_substring "no_route"));
  runs_no_stick m

(* 6 s with no place: the limit stated, not a second more. *)
let test_no_place_for_too_long _ =
  let nothing _ (p : Wire.probe_spec) =
    let maps = (Option.get p.camera_place).maps in
    let hits = List.map (fun _ -> None) maps in
    Wire.Camera_place { seq = 1; t_ms = 0.; hits }
  in
  let m = make ~search:nothing ignore in
  fails_for "way_lost" m ();
  assert_that m.player.north (all_of [ above 5.5; below 7. ])

let believed_at line =
  try Scanf.sscanf line "place at %f ms (frame %_d): believed" Option.some
  with Scanf.Scan_failure _ | End_of_file | Failure _ -> None

(* Companions stand in the player's way at the start while the sticks run on.
   No picture is read before the player runs down to the grass, and by then the
   maps nearest the count, that far ahead, show nothing of where the player is. *)
let test_held_at_the_start held_ms _ =
  let seen_ms = 5_000. in
  let shows m = m.t_ms >= seen_ms in
  let search = searching ~shows ~reach:1.6 () in
  let m =
    make ~search (fun m ->
        if m.t_ms < held_ms then m.player <- { north = 0.; east = 0. };
        if apart m.player { north = 25.; east = 0. } < 1. then m.talk <- true)
  in
  let straight =
    { to_a_scene with places = [ { x = 0.; y = 10. }; { x = 0.; y = 25. } ] }
  in
  assert_that (walks ~routes:[ ("over-the-hill", straight) ] m) is_ok;
  let first = List.fold_left Float.min infinity in
  assert_that
    (first (List.filter_map believed_at m.lines))
    (below (seen_ms +. 2_500.))

(* The player comes to the rock at 5 s, stands for a second and turns from it.
   With that second counted as run, the way leads back too soon and they come to
   it again. No picture is read before 11 s. *)
let test_held_at_a_rock _ =
  let rock = { near = 5.; far = 5.6; left = -1.; right = 1. } in
  let search = searching ~shows:(fun m -> m.t_ms >= 11_000.) () in
  let m = make ~search ~rock scene in
  let for_long = { to_a_scene with unplaced_ms = 25_000. } in
  assert_that (walks ~routes:[ ("over-the-hill", for_long) ] m) is_ok;
  let blocked line =
    String.split_on_char ' ' line |> List.exists (String.equal "blocked")
  in
  assert_that (List.filter blocked m.lines) (size_is 1)

(* The walk's camera looks down at the grass: no place can be read before it
   sees far. It is levelled on the run, once, and stays so. *)
let test_the_camera_is_levelled _ =
  let shows m = m.tilt < 20. in
  let level = ref [] in
  let m =
    make ~search:(searching ~shows ()) ~tilt:38. (fun m ->
        if m.t_ms > 17_000. then level := m.tilt :: !level;
        scene m)
  in
  m.player <- { m.player with east = 2. };
  let for_long = { to_a_scene with unplaced_ms = 25_000. } in
  assert_that (walks ~routes:[ ("over-the-hill", for_long) ] m) is_ok;
  assert_that (let_go_ms m) is_empty;
  let downward = List.filter (fun p -> snd p.right < 0.) m.played in
  assert_that downward is_empty;
  assert_that !level (each (all_of [ above (-2.); below 10. ]));
  assert_that m.t_ms (below 33_000.)

let () =
  run_test_tt_main
    ("a walk by a route's places"
    >::: [
           "places lead it" >:: test_places_lead_it;
           "places lead it after a flee" >:: test_places_lead_it_after_a_flee;
           "a scene that fades out" >:: test_a_scene_that_fades_out;
           "a talk far from the end" >:: test_a_talk_far_from_the_end;
           "held 2 s at the start" >:: test_held_at_the_start 2_000.;
           "held 3 s at the start" >:: test_held_at_the_start 3_000.;
           "held at a rock" >:: test_held_at_a_rock;
           "the camera is levelled" >:: test_the_camera_is_levelled;
           "no maps" >:: test_no_maps;
           "no such route" >:: test_no_such_route;
           "no place for too long" >:: test_no_place_for_too_long;
         ])
