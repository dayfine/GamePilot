(* A plan's walk by a route's places (Sv_walk_live.Live_place_route), played through
   the live race on a scripted daemon ({!Scripted_meadow}) that searches made-up
   maps: every 300 ms it takes a picture, and tells 200 ms later where each map
   puts the camera. *)

open OUnit2
open Matchers
open Scripted_meadow
module Route = Sv_rules.Goal_route
module Files = Sv_walk_live.Point_map_files

let tilt = 24.
let pose x y : Sv_motion.Goal_walk.pose = { x; y; heading = 0. }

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
  { id = "made up"; focal = 0.65625; maps = List.init 44 map }

let stand_of name =
  let named (f : Files.map) = f.place.name = name in
  (List.find named maps.maps).place.stand

(* Where the map's own axes have the meadow's camera now. *)
let hit m name : Wire.Camera_place.hit option =
  let tilt = m.world.camera.tilt in
  let { Sv_place.Point_map_place.player = from; tilt = map_tilt } =
    stand_of name
  in
  let behind tilt = Sv_place.Point_map_place.camera_behind ~tilt in
  let foot =
    Sv_overworld_sim.Sim_camera.foot m.world.camera ~behind:(behind tilt)
      ~player:m.world.player
  in
  Some
    {
      camera =
        {
          x = foot.x -. from.x;
          y = 0.;
          z = foot.y -. from.y +. behind map_tilt;
          yaw = m.world.camera.heading;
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

(* No map is found in a picture of a scene, nor in one [shows] says no of. *)
let searching ?(shows = fun _ -> true) ?(reach = infinity)
    ?(knows = fun _ (_ : World.vec) -> true) () =
  let looking = ref None and told = ref (Wire.Other `Null) in
  let asked = ref [] in
  let near m name =
    let from = (stand_of name).player in
    let from : World.vec = { x = from.x; y = from.y } in
    World.distance m.world.player from <= reach && knows m from
  in
  let hit m name = if near m name then hit m name else None in
  fun m (p : Wire.probe_spec) ->
    let maps = (Option.get p.camera_place).maps in
    let look () =
      let hits =
        List.map (if m.gone || not (shows m) then fun _ -> None else hit m) maps
      in
      let seen : Wire.Camera_place.t =
        { seq = m.frames; t_ms = m.world.t_ms; hits }
      in
      looking := Some (m.world.t_ms, seen)
    in
    if maps <> !asked then (
      asked := maps;
      looking := None;
      told := Wire.Other `Null);
    (match !looking with
    | None -> look ()
    | Some (at, _) when m.world.t_ms -. at >= every_ms -> look ()
    | Some (at, seen) when m.world.t_ms -. at >= takes_ms ->
        told := Wire.Camera_place seen
    | Some _ -> ());
    !told

let to_a_scene : Route.t =
  {
    read_by = Maps { set = "made up" };
    from = pose 0. 0.;
    via = [ { x = 0.; y = 10. } ];
    goal = { x = 5.; y = 25. };
    floor = Lawn;
    hazards = [];
    level_ground = Nowhere;
    unplaced_ms = 6_000.;
    described = { legs = []; landmarks = []; sights = [] };
  }

let routes = [ ("over-the-hill", to_a_scene) ]

let walks ?until ?(maps = Some maps) ?(routes = routes) m =
  walks_route ?until ~maps ~routes m "over-the-hill"

(* A scene that starts by itself around the route's last place. *)
let scene m =
  if World.distance m.world.player { x = 5.; y = 25. } < 1. then m.talk <- true

let beside east each_frame =
  let m = make ~search:(searching ()) each_frame in
  m.world.player <- { m.world.player with x = east };
  m

(* 2 to the right of where the walk takes it to be: by the count alone it would
   pass the scene there. *)
let test_places_lead_it _ =
  let m = beside 2. scene in
  assert_that (walks m) is_ok;
  assert_that (let_go_ms m) is_empty;
  assert_that m.world.t_ms (below 32_000.)

(* The flee sets the player down behind and to the left, not where counted. *)
let test_places_lead_it_after_a_flee _ =
  let fled = ref false in
  let m =
    beside 1. (fun m ->
        opens_a_battle ~at:8_000. m;
        if (not !fled) && m.world.t_ms > 12_950. && not m.menu then (
          fled := true;
          m.world.player <- { x = -1.5; y = m.world.player.y -. 2. });
        scene m)
  in
  assert_that (walks m) is_ok;
  assert_that !fled (equal_to true);
  let of_the_battle = String.starts_with ~prefix:"place in the battle: right" in
  assert_that (List.filter of_the_battle m.lines) (size_is 1);
  let after = List.filter (fun ms -> ms > 14_200.) (let_go_ms m) in
  assert_that after is_empty

(* Set down, the player is seen only from the maps well ahead, as on a console
   walk: they are asked first, not after two misses. *)
let test_the_maps_ahead_first_after_a_flee _ =
  let fled_ms = ref infinity in
  let knows m (from : World.vec) =
    m.world.t_ms < !fled_ms || from.y > m.world.player.y +. 1.5
  in
  let m =
    make ~search:(searching ~knows ()) (fun m ->
        opens_a_battle ~at:8_000. m;
        if !fled_ms = infinity && m.world.t_ms > 12_950. && not m.menu then
          fled_ms := m.world.t_ms;
        scene m)
  in
  assert_that (walks m) is_ok;
  let taken line =
    Option.bind (String.index_opt line ':') (fun i ->
        if String.starts_with ~prefix:" believed" (String.sub line (i + 1) 9)
        then Scanf.sscanf_opt line "place at %f ms" Fun.id
        else None)
  in
  let after = List.filter (fun ms -> ms > !fled_ms) in
  let first =
    List.fold_left Float.min infinity (after (List.filter_map taken m.lines))
  in
  assert_that (first -. !fled_ms) (below 1_500.)

(* The scene fades the picture out first: its box comes 3 s later. *)
let test_a_scene_that_fades_out _ =
  let gone_ms = ref infinity in
  let m =
    beside 0. (fun m ->
        if
          (not m.gone) && World.distance m.world.player { x = 5.; y = 25. } < 1.
        then (
          gone_ms := m.world.t_ms;
          m.gone <- true);
        if m.world.t_ms > !gone_ms +. 3_000. then m.talk <- true)
  in
  assert_that (walks m) is_ok;
  assert_that m.world.t_ms
    (all_of [ above (!gone_ms +. 3_000.); below 40_000. ])

let fails_for code m ?maps () =
  assert_that (walks ?maps m) (is_error_and_holds (contains_substring code))

let test_a_talk_far_from_the_end _ =
  let talks m = if m.world.t_ms >= 6_000. then m.talk <- true in
  fails_for "talk_off_route" (beside 0. talks) ()

(* The save is past the scene. *)
let test_no_scene_where_one_may_be_missing _ =
  let m = beside 1. ignore in
  assert_that (walks ~until:Dialog_if_any m) is_ok;
  assert_that (World.distance m.world.player { x = 5.; y = 25. }) (below 4.)

let test_a_scene_where_one_may_be_missing _ =
  let m = beside 1. scene in
  assert_that (walks ~until:Dialog_if_any m) is_ok;
  assert_that (let_go_ms m) is_empty

(* When the walk has stood at the route's end for half a second. *)
let at_the_end () =
  let at = ref infinity in
  let ended = String.starts_with ~prefix:"way: ended" in
  let look m =
    if !at = infinity && List.exists ended m.lines then
      at := m.world.t_ms +. 500.
  in
  (at, look)

let about_the_talk m =
  let says text line = Strings.Contains.substring line text in
  List.filter
    (fun line -> says "no talk came" line || says "the talk starts" line)
    m.lines

(* A wild Pokémon meets the player as it waits at the end for a talk. *)
let test_a_battle_where_a_scene_may_be_missing _ =
  let at, look = at_the_end () in
  let m =
    beside 1. (fun m ->
        look m;
        opens_a_battle ~at:!at m)
  in
  assert_that (walks ~until:Dialog_if_any m) is_ok;
  assert_that m.world.t_ms (above !at);
  assert_that (m.gone || m.menu) (equal_to false);
  assert_that (about_the_talk m) (one (contains_substring "no talk came"))

let test_a_fade_where_a_scene_may_be_missing _ =
  let at, look = at_the_end () in
  let m =
    beside 1. (fun m ->
        look m;
        m.gone <- m.world.t_ms >= !at;
        m.talk <- m.world.t_ms >= !at +. 3_000.)
  in
  assert_that (walks ~until:Dialog_if_any m) is_ok;
  assert_that (about_the_talk m) (one (contains_substring "the talk starts"));
  assert_that m.world.t_ms (below (!at +. 5_000.))

(* The talk is seen within half a second of its start. *)
let talks_from_the_end s m =
  if World.distance m.world.player { x = 5.; y = 25. } < s then m.talk <- true

let test_a_talk_past_the_limit _ =
  fails_for "talk_off_route" (beside 0. (talks_from_the_end 11.)) ()

let test_a_talk_within_the_limit _ =
  assert_that (walks (beside 0. (talks_from_the_end 9.9))) is_ok

let runs_no_stick m =
  assert_that (List.filter (fun p -> snd p.left > 0.) m.played) is_empty

let test_no_maps _ =
  let m = beside 0. ignore in
  fails_for "no_place_maps" m ~maps:None ();
  runs_no_stick m

let test_no_scene_where_one_must_come _ =
  let race =
    Sv_rules.Walk_args.Dialog_race { mode = Directional; stick = (0., 1.) }
  in
  let fails until =
    assert_that
      (walks ?until (beside 1. ignore))
      (is_error_and_holds (contains_substring "no scene came"))
  in
  List.iter fails [ None; Some race ]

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
  assert_that m.world.player.y (all_of [ above 5.5; below 7. ])

let believed_at line =
  try Scanf.sscanf line "place at %f ms (frame %_d): believed" Option.some
  with Scanf.Scan_failure _ | End_of_file | Failure _ -> None

(* Companions stand in the player's way at the start while the sticks run on.
   No picture is read before the player runs down to the grass, and by then the
   maps nearest the count, that far ahead, show nothing of where the player is. *)
let test_held_at_the_start held_ms _ =
  let seen_ms = 5_000. in
  let shows m = m.world.t_ms >= seen_ms in
  let search = searching ~shows ~reach:1.6 () in
  let m =
    make ~search (fun m ->
        if m.world.t_ms < held_ms then m.world.player <- { x = 0.; y = 0. };
        if World.distance m.world.player { x = 0.; y = 25. } < 1. then
          m.talk <- true)
  in
  let straight = { to_a_scene with goal = { x = 0.; y = 25. } } in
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
  let search = searching ~shows:(fun m -> m.world.t_ms >= 11_000.) () in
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
  let shows m = m.world.camera.tilt < 20. in
  let level = ref [] in
  let m =
    make ~search:(searching ~shows ()) ~tilt:38. (fun m ->
        if m.world.t_ms > 17_000. then level := m.world.camera.tilt :: !level;
        scene m)
  in
  m.world.player <- { m.world.player with x = 2. };
  let for_long = { to_a_scene with unplaced_ms = 25_000. } in
  assert_that (walks ~routes:[ ("over-the-hill", for_long) ] m) is_ok;
  assert_that (let_go_ms m) is_empty;
  let downward = List.filter (fun p -> snd p.right < 0.) m.played in
  assert_that downward is_empty;
  assert_that !level (each (all_of [ above (-2.); below 10. ]));
  assert_that m.world.t_ms (below 33_000.)

(* Two that stand by the way, a drop on the other side: with a new way every
   second each turn would have its room anew, and the walk would end over it. *)
let test_dodges_keep_off_a_drop _ =
  let stands x y = attacker ~from:{ x; y } ~speed:0. () in
  let edge = -0.7 and most_left = ref infinity in
  let m =
    make ~search:(searching ())
      ~others:[ stands 0.2 9.; stands 1.2 8.2 ]
      (fun m ->
        most_left := Float.min !most_left m.world.player.x;
        scene m)
  in
  let drop : Route.hazard =
    {
      id = "ledge";
      kind = Drop;
      points = [ { x = edge; y = 4. }; { x = edge; y = 16. } ];
    }
  in
  let beside_it = { to_a_scene with hazards = [ drop ] } in
  assert_that (walks ~routes:[ ("over-the-hill", beside_it) ] m) is_ok;
  assert_that !most_left (above edge);
  assert_that m.nearest (above 0.25)

(* {1 The log of the described legs} *)

let leg name headings_deg until : Sv_rules.Described_route.leg =
  {
    name;
    note = None;
    headings_deg;
    keep = None;
    slope = None;
    drop = [];
    confirm = [];
    until;
  }

(* As the route runs: ahead over grass, on over bare ground, then half right. *)
let told : Route.t =
  let half_right = Route.bearing { x = 0.; y = 10. } to_a_scene.goal in
  let legs =
    [
      leg "over the grass" [ 0. ] (Until_ground Bare);
      leg "on ahead" [ 0.; half_right ] (Until_heading half_right);
      leg "to the talk" [ half_right ] (Until_sight "dialog");
    ]
  in
  { to_a_scene with described = { legs; landmarks = []; sights = [] } }

let of_the_legs m =
  List.rev_map String.trim m.lines
  |> List.filter (String.starts_with ~prefix:"leg")

(* The number, the name and how far ahead, of a leg's first line. *)
let begun line =
  try
    Scanf.sscanf line "leg %d of 3 at %_f ms, right %_f ahead %f: %s@!"
      (fun n ahead name -> Some (n, name, ahead))
  with Scanf.Scan_failure _ | End_of_file | Failure _ -> None

let begins n name ahead =
  all_of
    [
      field (fun (n, _, _) -> n) (equal_to n);
      field (fun (_, name, _) -> name) (equal_to name);
      field (fun (_, _, ahead) -> ahead) ahead;
    ]

let walks_told ~grass_ahead each_frame =
  let m = make ~search:(searching ()) ~grass_ahead each_frame in
  assert_that (walks ~routes:[ ("over-the-hill", told) ] m) is_ok;
  of_the_legs m

(* The ground ahead is bare from 5 s on: 1.5 s of it end the first leg. *)
let test_the_legs_are_logged _ =
  let grass_ahead m = m.world.player.y < 5. in
  let lines = walks_told ~grass_ahead scene in
  assert_that
    (List.filter_map begun lines)
    (elements_are
       [
         begins 1 "over the grass" (float_equal 0. ~epsilon:0.05);
         begins 2 "on ahead" (all_of [ above 6.3; below 7.5 ]);
         begins 3 "to the talk" (all_of [ above 11.; below 14. ]);
       ]);
  assert_that
    (List.filter (String.starts_with ~prefix:"legs:") lines)
    (elements_are [ equal_to "legs: the walk ended on leg 3 of 3." ])

(* The battle's pictures show no grass, for 5 s and more. *)
let test_a_battle_ends_no_leg _ =
  let grass_ahead m = not (m.gone || m.menu) in
  let lines =
    walks_told ~grass_ahead (fun m ->
        opens_a_battle ~at:4_000. m;
        scene m)
  in
  assert_that
    (List.filter_map begun lines)
    (elements_are [ begins 1 "over the grass" (float_equal 0. ~epsilon:0.05) ])

let test_no_legs_no_lines _ =
  let m = beside 0. scene in
  assert_that (walks m) is_ok;
  assert_that (of_the_legs m) is_empty

let () =
  run_test_tt_main
    ("a walk by a route's places"
    >::: [
           "places lead it" >:: test_places_lead_it;
           "places lead it after a flee" >:: test_places_lead_it_after_a_flee;
           "the maps ahead first after a flee"
           >:: test_the_maps_ahead_first_after_a_flee;
           "a scene that fades out" >:: test_a_scene_that_fades_out;
           "no scene where one may be missing"
           >:: test_no_scene_where_one_may_be_missing;
           "a scene where one may be missing"
           >:: test_a_scene_where_one_may_be_missing;
           "a battle where a scene may be missing"
           >:: test_a_battle_where_a_scene_may_be_missing;
           "a fade where a scene may be missing"
           >:: test_a_fade_where_a_scene_may_be_missing;
           "no scene where one must come" >:: test_no_scene_where_one_must_come;
           "a talk far from the end" >:: test_a_talk_far_from_the_end;
           "a talk just past the limit" >:: test_a_talk_past_the_limit;
           "a talk just within the limit" >:: test_a_talk_within_the_limit;
           "held 2 s at the start" >:: test_held_at_the_start 2_000.;
           "held 3 s at the start" >:: test_held_at_the_start 3_000.;
           "held at a rock" >:: test_held_at_a_rock;
           "dodges keep off a drop" >:: test_dodges_keep_off_a_drop;
           "the camera is levelled" >:: test_the_camera_is_levelled;
           "the legs are logged" >:: test_the_legs_are_logged;
           "a battle ends no leg" >:: test_a_battle_ends_no_leg;
           "no legs, no lines" >:: test_no_legs_no_lines;
           "no maps" >:: test_no_maps;
           "no such route" >:: test_no_such_route;
           "no place for too long" >:: test_no_place_for_too_long;
         ])
