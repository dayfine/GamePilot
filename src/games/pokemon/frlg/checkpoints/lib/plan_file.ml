let ( let* ) = Result.bind
let fragments_asset = "src/games/pokemon/frlg/fragments/fragments.json"

let read_fragments () =
  Result.bind
    (Repo_io.Repo_files.read_json fragments_asset)
    (Engine_expand.Fragment_table.parse ~source:"fragments.json")

let fragments = lazy (read_fragments ())

let rec saves (e : Pokemon_engine.Plan.event) =
  match e.kind with
  | Save -> true
  | Named_action _ | Game _ -> e.way = Some "save_game"
  | Branch { then_; else_; _ } ->
      List.exists saves then_ || List.exists saves else_
  | Talk | Answer _ | Scene -> false

let saved_twice ~source (e : Pokemon_engine.Plan.event) =
  Printf.sprintf
    "%s: the last event %S saves the game: the series runner saves after a \
     pass (save-after-pass), so drop it."
    source e.id

let ends_unsaved ~source (plan : Pokemon_engine.Plan.t) =
  match List.rev plan.checkpoint.events with
  | last :: _ when saves last -> Error (saved_twice ~source last)
  | _ -> Ok plan

let decode ~source json =
  let* fragments = Lazy.force fragments in
  let* places = Frlg_places.Place_table.load () in
  let* json =
    Engine_expand.Fragment_calls.expand fragments
      (Frlg_places.Place_table.resolve places)
      ~source json
  in
  let* json =
    Checkpoints_expand.Place_routes.expand
      (Frlg_places.Place_table.routes places)
      ~source json
  in
  let* plan = Pokemon_engine.Plan_decode.decode ~source json in
  ends_unsaved ~source plan

let load path =
  Result.bind
    (Repo_io.Json_file.read path)
    (decode ~source:(Filename.basename path))

let substitute_party ~sweeper (party : Pokemon_engine.Postconditions.party) =
  let sub s = if s = "blastoise" then sweeper else s in
  let sub_slot (s : Pokemon_engine.Postconditions.slot) =
    { s with species = sub s.species }
  in
  match party with
  | Party_in_order l ->
      Pokemon_engine.Postconditions.Party_in_order (List.map sub l)
  | Party_includes { members; slots } ->
      Party_includes
        { members = List.map sub members; slots = List.map sub_slot slots }

let apply_postcondition_options options (p : Pokemon_engine.Postconditions.t) =
  match Run_options.find options "sweeper" with
  | Some sweeper when sweeper <> "blastoise" ->
      { p with party = Option.map (substitute_party ~sweeper) p.party }
  | _ -> p

(* What a prize costs on FireRed more than in the options' game: the plans
   promise the coins FireRed's prices leave. *)
let prize_saving options (e : Pokemon_engine.Plan.event) =
  let module G = Frlg_actions.Game_corner in
  match (e.kind, e.way) with
  | Named_action args, Some "redeem_prize_mon" -> (
      match G.prize_slot_of_args ~where:"" args with
      | Error _ -> 0
      | Ok row ->
          let cost prize = Option.fold ~none:0 ~some:snd prize in
          cost (G.prize_coins row) - cost (G.prize_coins ~options row))
  | _ -> 0

let coins_by_game options events (p : Pokemon_engine.Postconditions.t) =
  let saved =
    List.fold_left (fun sum e -> sum + prize_saving options e) 0 events
  in
  match p.coins with
  | Some (Engine_postcondition.Count.Gained n) ->
      { p with coins = Some (Gained (n + saved)) }
  | Some (Exactly _ | At_least _) | None -> p

let apply_options options (plan : Pokemon_engine.Plan.t) =
  let apply p =
    apply_postcondition_options options p
    |> coins_by_game options plan.checkpoint.events
  in
  Pokemon_engine.Plan.update
    ~postconditions:(Option.map apply plan.postconditions)
    plan
