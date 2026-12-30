module World = Sv_overworld_sim.Sim_world
module Shown = Sv_ways.Way_shown
module Json = Yojson.Safe.Util

type look = {
  place : World.vec;
  camera : float;
  shown : Shown.t;
  next : int option;  (** the walk's next picture, by its number of all *)
}

type t = {
  cell : float;
  corner : World.vec;
  rows : string array;
  huts : World.vec;
  battle_turns : float array;
  looks : look array;
}

(* {1 The file} *)

let numbers json = Json.(to_list json |> List.map to_number) |> Array.of_list

let vec json : World.vec =
  match numbers json with
  | [| x; y |] -> { x; y }
  | _ -> OUnit2.assert_failure "a place has two numbers"

(* "2.1#" is "..#". *)
let rec runs text at =
  if at >= String.length text then []
  else
    Scanf.sscanf
      (String.sub text at (String.length text - at))
      "%d%c%n"
      (fun n what read -> String.make n what :: runs text (at + read))

let row json = String.concat "" (runs (Json.to_string json) 0)

let ground_of = function
  | 'b' -> Some Sv_rules.Route_legs.Bare
  | 'g' -> Some Sv_rules.Route_legs.Grass
  | _ -> None

let rec sights landmark = function
  | picture :: left :: right :: rest ->
      (int_of_float picture, { Shown.landmark; left; right })
      :: sights landmark rest
  | _ -> []

let looks_of ~first json =
  let column key = Json.(member key json) in
  let x = numbers (column "right") and y = numbers (column "ahead") in
  let camera = numbers (column "camera") in
  let ground = Json.to_string (column "ground") in
  let some key =
    Json.(to_list (column key) |> List.map to_number_option) |> Array.of_list
  in
  let on_right = some "wall_on_right" and riverbed = some "riverbed" in
  let sights =
    Json.to_assoc (column "sights")
    |> List.concat_map (fun (name, l) ->
           sights name (Array.to_list (numbers l)))
  in
  let look i : look =
    let shown : Shown.t =
      {
        at_ms = 0.;
        camera = camera.(i);
        ground = ground_of ground.[i];
        sights =
          List.filter_map (fun (p, s) -> if p = i then Some s else None) sights;
        walls = { on_left = None; on_right = on_right.(i) };
        riverbed = riverbed.(i);
        near = None;
      }
    in
    let next = if i + 1 < Array.length x then Some (first + i + 1) else None in
    { place = { x = x.(i); y = y.(i) }; camera = camera.(i); shown; next }
  in
  List.init (Array.length x) look

let looks json =
  let add (first, all) one =
    let l = looks_of ~first one in
    (first + List.length l, l :: all)
  in
  let _, all = List.fold_left add (0, []) (Json.to_list json) in
  Array.of_list (List.concat (List.rev all))

let read file =
  let json = Yojson.Safe.from_file file in
  let ground = Json.member "ground" json in
  let number key = Json.(member key ground |> to_number) in
  {
    cell = number "cell";
    corner = { x = number "right_of"; y = number "ahead_of" };
    rows =
      Json.(member "rows" ground |> to_list |> List.map row) |> Array.of_list;
    huts = vec (Json.member "huts" json);
    battle_turns = numbers (Json.member "camera_turned_by_a_battle" json);
    looks = looks (Json.member "walks" json);
  }

(* {1 The ground} *)

let surface t ({ x; y } : World.vec) : World.surface =
  let cell v from = int_of_float (Float.floor ((v -. from) /. t.cell)) in
  let i = cell y t.corner.y and j = cell x t.corner.x in
  if i < 0 || i >= Array.length t.rows then Open
  else if j < 0 || j >= String.length t.rows.(i) then Open
  else
    match t.rows.(i).[j] with '#' -> Solid | 'D' -> Over_an_edge | _ -> Open

let huts t = t.huts
let one_of rng all = all.(Random.State.int rng (Array.length all))
let turned_by_a_battle t rng = one_of rng t.battle_turns

(* {1 The pictures} *)

(* Pictures 0.8 s apart, or 15 degrees, are equally far. *)
let apart look (at : World.vec) ~camera =
  let turned = Sv_rules.Goal_route.wrap (look.camera -. camera) in
  let part way unit = (way /. unit) ** 2. in
  part (World.distance look.place at) 0.8 +. part turned 15.

let fits look at ~camera = apart look at ~camera <= 9.
let nearest = 6

(* A picture read wrong is mostly followed by more of them, as on a walk. *)
let goes_on = 0.9

let look t rng ~after at ~camera =
  let next = Option.bind after (fun l -> l.next) in
  match Option.map (Array.get t.looks) next with
  | Some l when apart l at ~camera < 1.2 && Random.State.float rng 1. < goes_on
    ->
      l
  | _ ->
      let far = Array.map (fun l -> (apart l at ~camera, l)) t.looks in
      Array.sort (fun (a, _) (b, _) -> Float.compare a b) far;
      snd far.(Random.State.int rng nearest)

let taken_at look = look.place

let shows { shown; _ } ~turned ~at_ms : Shown.t =
  let from_there heading = Sv_rules.Goal_route.wrap (heading -. turned) in
  let sight (s : Shown.sight) =
    { s with left = from_there s.left; right = from_there s.right }
  in
  let { Shown.on_left; on_right } = shown.walls in
  {
    at_ms;
    camera = from_there shown.camera;
    ground = shown.ground;
    sights = List.map sight shown.sights;
    walls =
      {
        on_left = Option.map from_there on_left;
        on_right = Option.map from_there on_right;
      };
    riverbed = Option.map from_there shown.riverbed;
    near = None;
  }

let random_look t rng = one_of rng t.looks
