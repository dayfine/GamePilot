(* FireRed's tables in the plan expansion: a place on another floor of the
   Dept. Store is reached by the lift, from inside the store or outside it;
   heal_at looks its town's nurse up in the towns. *)

let plan_text ~start events =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "t", "title": "t", "start": %s, "events": [%s]},
       "execution": {}}|}
    start
    (String.concat ", " events)

let route id place =
  Printf.sprintf
    {|{"id": "%s", "kind": "route", "action": "run", "args": {"target": {"place": "%s"}}}|}
    id place

let at_1f =
  {|{"map": "CeladonCity_DepartmentStore_1F", "tiles": [[6, 2]], "facing": "south"}|}

let outside = {|{"map": "CeladonCity", "tiles": [[48, 12]], "facing": "south"}|}

let expanded ~start events () =
  match
    Frlg_checkpoints.Plan_file.decode ~source:"t"
      (Yojson.Safe.from_string (plan_text ~start events))
  with
  | Ok p ->
      String.concat "\n"
        (List.map Pokemon_engine.Plan_text.event p.checkpoint.events)
  | Error e -> e

let up_to_4f =
  "clerk: [run] route to CeladonCity_DepartmentStore_1F (6, 2) north\n\
   clerk.lift: [lift_floor] game_action {\"from\":\"1F\",\"to\":\"4F\"} => \
   CeladonCity_DepartmentStore_4F (6, 2) south\n\
   clerk.walk: [run] route to CeladonCity_DepartmentStore_4F (3, 11) south"

let heal_at town =
  Printf.sprintf
    {|{"id": "heal", "fragment": "heal_at", "args": {"town": "%s"}, "why": "full HP"}|}
    town

let lavender = {|{"map": "LavenderTown", "tiles": [[6, 6]], "facing": "south"}|}
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "plan_expansion"
    [
      case "a place on the floor the player is on: one route"
        (expanded ~start:at_1f [ route "save" "celadon_dept_store_1f_save" ])
        "save: [run] route to CeladonCity_DepartmentStore_1F (6, 2) south";
      case "a place on another floor: to the lift, the ride, the walk"
        (expanded ~start:at_1f [ route "clerk" "celadon_dept_store_4f_clerk" ])
        up_to_4f;
      case "from outside the store: the same, from 1F's lift"
        (expanded ~start:outside
           [ route "clerk" "celadon_dept_store_4f_clerk" ])
        up_to_4f;
      case "from 4F to outside: down to 1F first"
        (expanded ~start:at_1f
           [
             route "clerk" "celadon_dept_store_4f_clerk";
             route "out" "celadon_dept_store_west_door_outside";
           ])
        (up_to_4f
       ^ "\n\
          out: [run] route to CeladonCity_DepartmentStore_4F (6, 2) north\n\
          out.lift: [lift_floor] game_action {\"from\":\"4F\",\"to\":\"1F\"} \
          => CeladonCity_DepartmentStore_1F (6, 2) south\n\
          out.walk: [run] route to CeladonCity (11, 15) south");
      case "a ride that lets the player out on the place: no walk"
        (expanded ~start:at_1f
           [
             route "clerk" "celadon_dept_store_4f_clerk";
             route "down" "celadon_dept_store_1f_save";
           ])
        (up_to_4f
       ^ "\n\
          down: [run] route to CeladonCity_DepartmentStore_4F (6, 2) north\n\
          down.lift: [lift_floor] game_action {\"from\":\"4F\",\"to\":\"1F\"} \
          => CeladonCity_DepartmentStore_1F (6, 2) south");
      case "heal_at: the walk to the town's nurse, then the heal"
        (expanded ~start:lavender [ heal_at "lavender" ])
        "heal.walk: [run] route to LavenderTown_PokemonCenter_1F (7, 4) north\n\
         heal: heal";
      case "heal_at an unknown town suggests the nearest"
        (expanded ~start:lavender [ heal_at "lavendar" ])
        "t: checkpoint.events[0]: no town \"lavendar\"; did you mean lavender?";
    ];
  let open Grid_geometry in
  let module PE = Pokemon_engine.Plan in
  let decode_events ~start events =
    match
      Frlg_checkpoints.Plan_file.decode ~source:"t"
        (Yojson.Safe.from_string (plan_text ~start events))
    with
    | Ok p -> Ok p.checkpoint.events
    | Error e -> Error e
  in
  let show_item (id, kind, way) =
    let k =
      match kind with
      | `Route (m, ts, f) ->
          Printf.sprintf "Route(%s, [%s], %s)" m
            (String.concat ";" (List.map Tile_pos.to_string ts))
            (Option.fold ~none:"none" ~some:Direction.name f)
      | `Heal -> "Heal"
      | `Action args -> "Action(" ^ Yojson.Safe.to_string (`Assoc args) ^ ")"
      | `Other -> "Other"
    in
    Printf.sprintf "(%s, %s, %s)" id k (Option.value ~default:"None" way)
  in
  let show_res show_ok = function
    | Ok xs -> "Ok [\n  " ^ String.concat ";\n  " (List.map show_ok xs) ^ "\n]"
    | Error e -> "Error " ^ e
  in
  let check_eq ~show name expected actual =
    if expected <> actual then (
      Printf.eprintf "FAIL plan_expansion: %s\nexpected: %s\nactual:   %s\n%!"
        name (show expected) (show actual);
      exit 1)
  in
  let show_id_way (id, way) =
    Printf.sprintf "(%s, %s)" id (Option.value ~default:"None" way)
  in
  let summarize (e : PE.event) =
    match e.kind with
    | PE.Game (Route { target = { map; tiles; facing }; _ }) ->
        (e.id, `Route (map, tiles, facing), e.way)
    | PE.Game Heal -> (e.id, `Heal, e.way)
    | PE.Named_action args -> (e.id, `Action args, e.way)
    | _ -> (e.id, `Other, e.way)
  in
  let outdoors = {|{"anywhere": "outdoors"}|} in
  let grass_call =
    {|{"id": "ekans", "fragment": "wild_rng_grass_catch",
       "args": {"town": "route10", "spot": "route10_north_grass",
                "location": "route_10", "species": "ekans"}}|}
  in
  let grass_events =
    Result.map (List.map summarize)
      (decode_events ~start:outdoors [ grass_call ])
  in
  check_eq ~show:(show_res show_item)
    "wild_rng_grass_catch expands to 6 typed events"
    (Ok
       [
         ("ekans.fly", `Action [ ("town", `String "Route10") ], Some "fly");
         ( "ekans.to_spot",
           `Route
             ("Route10", [ { Tile_pos.x = 12; y = 8 } ], Some Direction.East),
           Some "run" );
         ("ekans.save_before", `Action [], Some "save_game");
         ( "ekans.catch",
           `Action
             [
               ("method", `String "grass");
               ("species", `String "ekans");
               ("location", `String "route_10");
             ],
           Some "wild_rng" );
         ("ekans.save_catch", `Action [], Some "save_game");
         ( "ekans.to_pc",
           `Route
             ( "Route10_PokemonCenter_1F",
               [ { Tile_pos.x = 11; y = 2 } ],
               Some Direction.North ),
           Some "run" );
       ])
    grass_events;
  let at_route10_pc =
    {|{"map": "Route10_PokemonCenter_1F", "tiles": [[11, 2]], "facing": "north"}|}
  in
  let store_call =
    {|{"id": "ekans", "fragment": "store_catch_at_center",
       "args": {"town": "route10", "species": "ekans"}}|}
  in
  let store_events =
    Result.map (List.map summarize)
      (decode_events ~start:at_route10_pc [ store_call ])
  in
  check_eq ~show:(show_res show_item)
    "store_catch_at_center expands to 5 typed events"
    (Ok
       [
         ( "ekans.evolve",
           `Action [ ("species", `String "ekans") ],
           Some "evolve_catch" );
         ( "ekans.deposit",
           `Action
             [
               ("species", `List [ `String "ekans" ]);
               ("evolved", `Bool true);
               ("to", `String "living_dex_stage");
             ],
           Some "pc_deposit" );
         ( "ekans.to_nurse",
           `Route
             ( "Route10_PokemonCenter_1F",
               [ { Tile_pos.x = 7; y = 4 } ],
               Some Direction.North ),
           Some "run" );
         ("ekans.heal", `Heal, None);
         ( "ekans.outside",
           `Route
             ("Route10", [ { Tile_pos.x = 13; y = 21 } ], Some Direction.South),
           Some "run" );
       ])
    store_events;
  let surf_call =
    {|{"id": "psyduck", "fragment": "wild_rng_surf_catch",
       "args": {"town": "vermilion", "shore": "vermilion_center_outside",
                "location": "viridian_city", "species": "psyduck",
                "land": "north"}}|}
  in
  let surf_ids =
    Result.map
      (List.map (fun (e : PE.event) -> (e.id, e.way)))
      (decode_events ~start:outdoors [ surf_call ])
  in
  check_eq ~show:(show_res show_id_way)
    "wild_rng_surf_catch includes surf and wild_rng"
    (Ok
       [
         ("psyduck.fly", Some "fly");
         ("psyduck.to_shore", Some "run");
         ("psyduck.surf", Some "surf");
         ("psyduck.save_before", Some "save_game");
         ("psyduck.catch", Some "wild_rng");
         ("psyduck.save_catch", Some "save_game");
         ("psyduck.step_off", Some "surf_off");
         ("psyduck.to_pc", Some "run");
       ])
    surf_ids;
  let fish_call =
    {|{"id": "shellder", "fragment": "wild_rng_fish_catch",
       "args": {"town": "vermilion", "shore": "vermilion_center_outside",
                "location": "vermilion_city", "species": "shellder"}}|}
  in
  let fish_ids =
    Result.map
      (List.map (fun (e : PE.event) -> (e.id, e.way)))
      (decode_events ~start:outdoors [ fish_call ])
  in
  check_eq ~show:(show_res show_id_way)
    "wild_rng_fish_catch expands to 7 events, the rod registered before the \
     save"
    (Ok
       [
         ("shellder.fly", Some "fly");
         ("shellder.to_shore", Some "run");
         ("shellder.register_rod", Some "register_item");
         ("shellder.save_before", Some "save_game");
         ("shellder.catch", Some "wild_rng");
         ("shellder.save_catch", Some "save_game");
         ("shellder.to_pc", Some "run");
       ])
    fish_ids;
  let at_counter =
    {|{"map": "CeladonCity_GameCorner_PrizeRoom", "tiles": [[4, 4]],
       "facing": "north"}|}
  in
  let to_counter_call =
    {|{"id": "scyther", "fragment": "gift_rng_prize_to_counter",
       "args": {"town": "vermilion", "counter": "celadon_prize_room_mon_clerk",
                "species": "scyther"}}|}
  in
  let gift_call =
    {|{"id": "scyther", "fragment": "gift_rng_prize",
       "args": {"town": "vermilion", "counter": "celadon_prize_room_mon_clerk",
                "species": "scyther", "prize_row": "3",
                "end": "celadon_prize_room_outside"}}|}
  in
  let gift_ids =
    Result.map
      (List.map (fun (e : PE.event) -> (e.id, e.way)))
      (decode_events ~start:at_counter [ gift_call ])
  in
  let to_counter_ids =
    Result.map
      (List.map (fun (e : PE.event) -> (e.id, e.way)))
      (decode_events ~start:outdoors [ to_counter_call ])
  in
  check_eq ~show:(show_res show_id_way)
    "gift_rng_prize_to_counter expands to 2 events"
    (Ok [ ("scyther.fly", Some "fly"); ("scyther.to_counter", Some "run") ])
    to_counter_ids;
  check_eq ~show:(show_res show_id_way) "gift_rng_prize expands to 6 events"
    (Ok
       [
         ("scyther.claim", Some "gift_rng");
         ("scyther.save_claim", Some "save_game");
         ("scyther.to_pc", Some "run");
         ("scyther.evolve", Some "evolve_catch");
         ("scyther.deposit", Some "pc_deposit");
         ("scyther.outside", Some "run");
       ])
    gift_ids;
  let bad_spot =
    {|{"id": "ekans", "fragment": "wild_rng_grass_catch",
       "args": {"town": "route10", "spot": "route10_north_gras",
                "location": "route_10", "species": "ekans"}}|}
  in
  check_eq
    ~show:(show_res (fun (e : PE.event) -> e.id))
    "unknown place arg fails with suggestion"
    (Error
       "t: checkpoint.events[0]: no place \"route10_north_gras\"; did you mean \
        route10_north_grass?")
    (decode_events ~start:outdoors [ bad_spot ]);
  let world = Result.get_ok (Frlg_checkpoints.Checkpoint_run.load_world ()) in
  let route_ok from ~avoid_holes (target : Pokemon_engine.Pose.grid) =
    let world = Frlg_overworld.Frlg_steps.with_avoid_holes world ~avoid_holes in
    match
      Frlg_overworld.Route_target.place_of world from |> fun r ->
      Result.bind r (fun start ->
          Frlg_overworld.Route_target.plan world ~from:start ~facing:None target)
    with
    | Ok _ -> Ok ()
    | Error e -> Error e
  in
  let pose_of (g : Pokemon_engine.Pose.grid) : Pokemon_engine.Pose.observed =
    { at_map = g.map; at_tile = List.hd g.tiles; faces = g.facing }
  in
  let verify_plan_routes (plan : PE.t) =
    let step (pos, errs) (e : PE.event) =
      match (e.kind, e.declared_after) with
      | PE.Game (Route { target; avoid_holes; _ }), _ ->
          let errs =
            match pos with
            | None -> (e.id ^ ": no starting pose") :: errs
            | Some from -> (
                match route_ok from ~avoid_holes target with
                | Ok () -> errs
                | Error msg -> (e.id ^ ": " ^ msg) :: errs)
          in
          (Some (pose_of target), errs)
      | _, Some (Grid g) -> (Some (pose_of g), errs)
      | _ -> (pos, errs)
    in
    List.rev (snd (List.fold_left step (None, []) plan.checkpoint.events))
  in
  let check_dex_plan rel ~expected_id ~expected_events ~expected_town
      ~catch_index ~expected_species =
    let path = Option.get (Repo_io.Repo_files.locate rel) in
    let plan = Result.get_ok (Frlg_checkpoints.Plan_file.load path) in
    check_eq ~show:Fun.id (expected_id ^ " id") expected_id
      plan.checkpoint.checkpoint_id;
    check_eq ~show:string_of_int
      (Printf.sprintf "%s expands to %d events" expected_id expected_events)
      expected_events
      (List.length plan.checkpoint.events);
    let fly_town =
      match (List.hd plan.checkpoint.events).kind with
      | PE.Named_action args -> List.assoc_opt "town" args
      | _ -> None
    in
    check_eq
      ~show:(Option.fold ~none:"None" ~some:Yojson.Safe.to_string)
      (expected_id ^ " flies to " ^ expected_town)
      (Some (`String expected_town))
      fly_town;
    let catch_species =
      match (List.nth plan.checkpoint.events catch_index).kind with
      | PE.Named_action args -> List.assoc_opt "species" args
      | _ -> None
    in
    check_eq
      ~show:(Option.fold ~none:"None" ~some:Yojson.Safe.to_string)
      (expected_id ^ " targets " ^ expected_species)
      (Some (`String expected_species))
      catch_species;
    check_eq
      ~show:(fun xs -> "[" ^ String.concat "; " xs ^ "]")
      (expected_id ^ " routes validly on PokemonSimulation maps")
      [] (verify_plan_routes plan)
  in
  check_dex_plan
    "src/games/pokemon/frlg/programs/dex_collection/plans/05-growlithe.plan.json"
    ~expected_id:"05-growlithe" ~expected_events:11 ~expected_town:"CeladonCity"
    ~catch_index:3 ~expected_species:"growlithe";
  check_dex_plan
    "src/games/pokemon/frlg/programs/dex_collection/plans/06-oddish.plan.json"
    ~expected_id:"06-oddish" ~expected_events:11 ~expected_town:"SaffronCity"
    ~catch_index:3 ~expected_species:"oddish";
  check_dex_plan
    "src/games/pokemon/frlg/programs/dex_collection/plans/07-psyduck.plan.json"
    ~expected_id:"07-psyduck" ~expected_events:13 ~expected_town:"ViridianCity"
    ~catch_index:4 ~expected_species:"psyduck";
  check_dex_plan
    "src/games/pokemon/frlg/programs/dex_collection/plans/09-shellder.plan.json"
    ~expected_id:"09-shellder" ~expected_events:12
    ~expected_town:"VermilionCity" ~catch_index:4 ~expected_species:"shellder";
  let dex_plan rel =
    Result.get_ok
      (Frlg_checkpoints.Plan_file.load
         (Option.get (Repo_io.Repo_files.locate rel)))
  in
  let dir = "src/games/pokemon/frlg/programs/dex_collection/plans/" in
  let to_counter = dex_plan (dir ^ "10-0-scyther-to-counter.plan.json") in
  let claim = dex_plan (dir ^ "10-scyther.plan.json") in
  check_eq ~show:string_of_int "10-0-scyther-to-counter expands to 2 events" 2
    (List.length to_counter.checkpoint.events);
  check_eq ~show:string_of_int "10-scyther expands to 6 events" 6
    (List.length claim.checkpoint.events);
  check_eq
    ~show:(fun xs -> "[" ^ String.concat "; " xs ^ "]")
    "10-0-scyther-to-counter routes validly on PokemonSimulation maps" []
    (verify_plan_routes to_counter)
