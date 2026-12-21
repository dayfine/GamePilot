module J = Json_field

type action = Ball | Bait | Rock | Run
type t = (string * action list array) list

let asset = "src/games/pokemon/frlg/assets/safari_optimal_actions.json"
let max_balls = 30
let ( let* ) = J.( let* )

(* parse_safari_action: 0 BALL, 1 BAIT, 2 ROCK, 3 RUN. *)
let action_of ~where = function
  | `Int 0 -> Ok Ball
  | `Int 1 -> Ok Bait
  | `Int 2 -> Ok Rock
  | `Int 3 -> Ok Run
  | _ -> J.error "%san action is not 0..3" where

let row ~where = function
  | `List actions -> J.map_list (action_of ~where) actions
  | _ -> J.error "%sa row is not a list" where

let rows species = function
  | `List rows when List.length rows = max_balls ->
      let where = species ^ ": " in
      Result.map Array.of_list (J.map_list (row ~where) rows)
  | _ -> J.error "%s: not %d rows" species max_balls

let of_json json =
  let* obj = J.as_object "safari_optimal_actions.json" json in
  J.map_list
    (fun (species, json) ->
      Result.map (fun table -> (species, table)) (rows species json))
    obj

let loaded = lazy (Result.bind (Repo_io.Repo_files.read_json asset) of_json)
let load () = Lazy.force loaded

let actions t ~species ~balls_left =
  match List.assoc_opt species t with
  | Some table when balls_left >= 1 && balls_left <= Array.length table ->
      table.(balls_left - 1)
  | Some _ | None -> []

let turn actions n = Option.value ~default:Ball (List.nth_opt actions n)

let name = function
  | Ball -> "BALL"
  | Bait -> "BAIT"
  | Rock -> "ROCK"
  | Run -> "RUN"
