open Home_dex_plan

type game = Scarlet | Violet | Sword | Shield

let games = [ Scarlet; Violet; Sword; Shield ]

let game_name = function
  | Scarlet -> "scarlet"
  | Violet -> "violet"
  | Sword -> "sword"
  | Shield -> "shield"

let game_of_name name =
  match List.find_opt (fun game -> game_name game = name) games with
  | Some game -> Ok game
  | None ->
      Error
        (Printf.sprintf "unknown game %s: expected one of %s" name
           (String.concat ", " (List.map game_name games)))

type outcome = Moved | Marked | Refused | Empty

let outcomes = [ Moved; Marked; Refused; Empty ]

let outcome_name = function
  | Moved -> "moved"
  | Marked -> "marked"
  | Refused -> "refused"
  | Empty -> "empty"

type observation = { place : Home_box.place; outcome : outcome }

module Places = Map.Make (struct
  type t = int * int

  let compare = compare
end)

type t = (game * outcome) list Places.t

let empty = Places.empty

let record game t (seen : observation) =
  let key = (seen.place.box, seen.place.slot) in
  let before = Option.value ~default:[] (Places.find_opt key t) in
  let others = List.filter (fun (other, _) -> other <> game) before in
  Places.add key ((game, seen.outcome) :: others) t

let fold t game observations = List.fold_left (record game) t observations

let outcome t game (place : Home_box.place) =
  Option.bind (Places.find_opt (place.box, place.slot) t) (List.assoc_opt game)

let places t =
  List.map (fun ((box, slot), _) -> { Home_box.box; slot }) (Places.bindings t)
