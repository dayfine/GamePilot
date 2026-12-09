open Engine_plan_format.Plan_fields
module F = Json_field

let ( let* ) = F.( let* )
let by_game_key = "by_game"

(* As [--options game] names them. *)
let games = [ "scarlet"; "violet" ]

let game_args ~where ~overrides ~shared game =
  match List.assoc_opt game overrides with
  | None -> Ok (where, shared)
  | Some (`Assoc own) when List.mem_assoc by_game_key own ->
      F.error "%sby_game.%s: by_game does not nest." where game
  | Some (`Assoc own) ->
      let kept =
        List.filter (fun (k, _) -> not (List.mem_assoc k own)) shared
      in
      Ok (Printf.sprintf "%sby_game.%s: " where game, kept @ own)
  | Some _ -> F.error "%sby_game.%s must be an object." where game

let for_game read ~where ~overrides ~shared game =
  let* where, args = game_args ~where ~overrides ~shared game in
  read ~where args

let by_game read ~where args =
  match List.assoc_opt by_game_key args with
  | None -> read ~where args
  | Some (`Assoc (_ :: _ as overrides)) ->
      let shared = List.remove_assoc by_game_key args in
      let* () = known_fields_only ~where:(where ^ "by_game.") games overrides in
      let* scarlet = for_game read ~where ~overrides ~shared "scarlet" in
      let* violet = for_game read ~where ~overrides ~shared "violet" in
      Ok (Sv_rules.Action.By_game { scarlet; violet })
  | Some _ ->
      F.error "%sby_game must be an object naming scarlet or violet." where
