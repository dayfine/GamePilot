open Pokemon_rules
open Pokemon_action
open Engine_plan_format.Plan_fields
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so args with two bad fields report the same
   one. *)

let target ~where args =
  let* target = object_field ~where "target" args in
  Pose_decode.grid_pose ~where:(where ^ "target.") target

let fight_wild ~where args = F.bool_or ~where ~default:false "fight_wild" args

let leg ~where obj : (leg, string) result =
  let* () = known_fields_only ~where [ "direction"; "tiles" ] obj in
  let* tiles = F.int ~where "tiles" obj in
  let+ direction = Grid_maps.Grid_field.direction ~where "direction" obj in
  { direction; tiles }

let item ~where obj : (item, string) result =
  let* () = known_fields_only ~where [ "item"; "quantity" ] obj in
  let* quantity = F.int ~where "quantity" obj in
  let+ item = F.string ~where "item" obj in
  { item; quantity }

let list_of ~where key args read =
  let* () = required ~where key args in
  F.records ~where key args read

(* Each optional arg of a route and the games whose plans may set it: the
   games whose walk honours it, so a plan cannot ask a game for a walk it does
   not have. FRLG's walk honours them all; BDSP's maps have holes too. *)
let route_arg_games =
  [
    ("fight_wild", [ "frlg" ]);
    ("fight_trainers", [ "frlg" ]);
    ("avoid_holes", [ "frlg"; "bdsp" ]);
    ("count_tiles", [ "frlg" ]);
  ]

let not_in_game ~where ~game (name, games) =
  F.error "%s%s is not valid in a %s plan: only %s plans take it." where name
    game
    (String.concat " and " games)

let check_route_games ~game ~where args =
  match
    List.find_opt
      (fun (name, games) ->
        Option.is_some (F.find name args) && not (List.mem game games))
      route_arg_games
  with
  | Some unsupported -> not_in_game ~where ~game unsupported
  | None -> Ok ()

(* A well-formed arg its game does not take is reported after any malformed
   one. *)
let route ~game ~where args =
  let* avoid_holes = F.bool_or ~where ~default:true "avoid_holes" args in
  let* count_tiles = F.bool_or ~where ~default:false "count_tiles" args in
  let* fight_trainers = F.bool_or ~where ~default:false "fight_trainers" args in
  let* fight_wild = fight_wild ~where args in
  let* target = target ~where args in
  let+ () = check_route_games ~game ~where args in
  Route { target; fight_wild; fight_trainers; avoid_holes; count_tiles }

let legs ~where args =
  let* fight_wild = fight_wild ~where args in
  let+ legs = list_of ~where "legs" args leg in
  Legs { legs; fight_wild }

let ready ~where args =
  Result.map (fun target -> Ready target) (target ~where args)

let step ~where args =
  Result.map
    (fun direction -> Step direction)
    (Grid_maps.Grid_field.direction ~where "direction" args)

let battle ~where args =
  let+ may_lose = F.bool_or ~where ~default:false "may_lose" args in
  Battle { may_lose }

let train ~where args =
  Result.map (fun battles -> Train battles) (F.int ~where "battles" args)

let shop ~where args =
  Result.map (fun items -> Shop items) (list_of ~where "items" args item)

let no_args kind ~where:_ _ = Ok kind

(* Each kind: its name, the args it takes, and how to read them in a plan of
   [game]. *)
let kinds ~game =
  [
    ("new_game", [], no_args New_game);
    ("game_settings", [], no_args Game_settings);
    ("heal", [], no_args Heal);
    ("route", "target" :: List.map fst route_arg_games, route ~game);
    ("ready", [ "target" ], ready);
    ("legs", [ "legs"; "fight_wild" ], legs);
    ("step", [ "direction" ], step);
    ("battle", [ "may_lose" ], battle);
    ("train", [ "battles" ], train);
    ("shop", [ "items" ], shop);
  ]

(* A kind's decoder: its args checked against the ones it takes, then read. *)
let checked allowed read ~where args =
  let* () = known_fields_only ~where allowed args in
  read ~where args

let decoder ~game name =
  List.find_map
    (fun (named, allowed, read) ->
      if named = name then Some (checked allowed read) else None)
    (kinds ~game)
