module J = Json_field
module B = Pokemon_battle

type lead = Switch_to_sweeper

type heal =
  | Nurse of Pokemon_engine.Pose.grid
  | Pad of Pokemon_engine.Pose.grid

type strategy = {
  name : string;
  spot : Pokemon_engine.Pose.grid;
  pace : Grid_geometry.Direction.t;
  lead : lead;
  heal : heal;
  heal_every : int;
}

type goal = {
  species : string;
  target_level : int;
  learn_move : string;
  learn_slot : int;
}

type t = {
  goal : goal;
  strategy : strategy;
  sweeper : string;
  sweeper_moves : int list;
  max_battles : int;
  round : bool;
}

let default_strategy = "victory_road_2f"
let asset = "src/games/pokemon/frlg/assets/grind_strategies.json"
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so args with two bad fields report the same
   one. *)

let tile ~where obj : (Grid_geometry.Tile_pos.t, string) result =
  let* value = J.field ~where "tile" obj in
  match value with
  | `List [ `Int x; `Int y ] -> Ok { Grid_geometry.Tile_pos.x; y }
  | _ -> J.error "%stile is not [x, y]." where

let pose ~where key obj : (Pokemon_engine.Pose.grid, string) result =
  let* p = J.field ~where key obj in
  let* p = J.as_object (where ^ key ^ ": ") p in
  let where = where ^ key ^ "." in
  let* facing = Grid_maps.Grid_field.direction ~where "facing" p in
  let* tile = tile ~where p in
  let+ map = J.string ~where "map" p in
  { Pokemon_engine.Pose.map; tiles = [ tile ]; facing = Some facing }

let lead ~where obj =
  let* lead = J.string ~where "lead" obj in
  match lead with
  | "switch" -> Ok Switch_to_sweeper
  | "solo_when_sure" ->
      J.error
        "%slead solo_when_sure needs a foe species reader and the grinder's \
         level, which FireRed lacks."
        where
  | other -> J.error "%slead %s is not switch." where other

let heal ~where obj =
  let* h = J.field ~where "heal" obj in
  let* h = J.as_object (where ^ "heal: ") h in
  let where = where ^ "heal." in
  if J.has "nurse" h then Result.map (fun p -> Nurse p) (pose ~where "nurse" h)
  else if J.has "pad" h then Result.map (fun p -> Pad p) (pose ~where "pad" h)
  else J.error "%s needs nurse or pad." where

let strategy i json =
  let where = J.item_where "grind_strategies.json: " "strategies" i in
  let* obj = J.as_object where json in
  let* heal_every = J.int ~where "heal_every" obj in
  let* heal = heal ~where obj in
  let* lead = lead ~where obj in
  let* pace = Grid_maps.Grid_field.direction ~where "pace" obj in
  let* spot = pose ~where "spot" obj in
  let+ name = J.string ~where "name" obj in
  { name; spot; pace; lead; heal; heal_every }

let strategies_of_json json =
  let where = "grind_strategies.json: " in
  let* obj = J.as_object where json in
  let* strategies = J.list_opt ~where "strategies" obj in
  J.mapi_list strategy (Option.value strategies ~default:[])

let read () =
  Result.bind (Repo_io.Repo_files.read_json asset) strategies_of_json

let table = lazy (read ())
let load_strategies () = Lazy.force table
let where = "grind: "
let move_slots = 4

let move_slot key obj =
  let* n = J.int ~where key obj in
  if n < 1 || n > move_slots then
    J.error "%s%s is %d, not a move slot (1-4)." where key n
  else Ok (n - 1)

let move_slot_list obj =
  let* slots = J.list_opt ~where "sweeper_moves" obj in
  match slots with
  | Some (_ :: _ as l) ->
      J.map_list
        (function
          | `Int n when n >= 1 && n <= move_slots -> Ok (n - 1)
          | _ -> J.error "%ssweeper_moves holds a non move slot." where)
        l
  | _ -> J.error "%ssweeper_moves must list move slots (1-4)." where

let named strategies obj =
  let* name = J.string_opt ~where "strategy" obj in
  let name = Option.value name ~default:default_strategy in
  match List.find_opt (fun s -> s.name = name) strategies with
  | Some s -> Ok s
  | None -> J.error "%sstrategy %s is not in grind_strategies.json." where name

let goal obj =
  let* learn_slot = move_slot "learn_slot" obj in
  let* learn_move = J.string ~where "learn_move" obj in
  let* target_level = J.int ~where "target_level" obj in
  let+ species = J.string ~where "species" obj in
  { species; target_level; learn_move; learn_slot }

let read_args strategies obj =
  let* round = J.bool_or ~where ~default:false "round" obj in
  let* max_battles = J.int ~where "max_battles" obj in
  let* sweeper_moves = move_slot_list obj in
  let* sweeper = J.string ~where "sweeper" obj in
  let* strategy = named strategies obj in
  let+ goal = goal obj in
  { goal; strategy; sweeper; sweeper_moves; max_battles; round }

let decode strategies obj =
  Result.map_error
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args")
    (read_args strategies obj)

let sweeper_moves_option = "sweeper_moves"

let apply_options options t =
  let sweeper =
    Option.value (Run_options.find options "sweeper") ~default:t.sweeper
  in
  let slots = Run_options.list options sweeper_moves_option in
  let from_zero slot = Option.map pred (int_of_string_opt slot) in
  let sweeper_moves =
    Option.fold ~none:t.sweeper_moves ~some:(List.filter_map from_zero) slots
  in
  { t with sweeper; sweeper_moves }

let met goal ~known = List.mem goal.learn_move known
let heal_due s ~since_heal = since_heal >= s.heal_every

(* The sweeper's place: party slot 1 counted from 0 (the grinder leads). *)
let sweeper_slot = 1

let level_up_policy t =
  let rule : B.Level_up_policy.move_rule =
    { learn = t.goal.learn_move; replacing = Slot t.goal.learn_slot }
  in
  B.Level_up_policy.for_everyone { rules = [ rule ]; evolve = false; keep = [] }

let battle_script t =
  let opening =
    match t.strategy.lead with
    | Switch_to_sweeper -> [ B.Battle_script.Switch sweeper_slot ]
  in
  B.Battle_script.make ~opening
    ~send_ins:[ { slot = sweeper_slot; then_ = None } ]
    ~switch_refused:Flee ~level_up:(level_up_policy t)
    (Attack { slots = t.sweeper_moves; target = Default; backups = [] })

let describe t =
  Printf.sprintf "%s to Lv %d for %s (into move %d) at %s, %s fighting"
    t.goal.species t.goal.target_level t.goal.learn_move (t.goal.learn_slot + 1)
    t.strategy.name t.sweeper
  ^ if t.round then ", one round" else ""
