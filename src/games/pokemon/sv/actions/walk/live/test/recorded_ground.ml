module World = Sv_overworld_sim.Sim_world
module Shown = Sv_ways.Way_shown
module Ways = Sv_ground_shape.Ways_ahead
module Json = Yojson.Safe.Util

type picture = {
  place : World.vec;
  camera : float;
  shown : Shown.t;
  close : Ways.way list option;  (** the ground close ahead *)
  next : int option;  (** the walk's next picture, by its number of all *)
}

(* A picture that shows the ground close ahead, and how far rock and edges lay
   round the player. *)
type shape = { ways : Ways.way list; round : float array; number : int }

type look = {
  picture : picture;
  shape : shape;
  facing : float;  (** the player's own camera *)
  at : World.vec;  (** the player's own place *)
}

type t = {
  surface : World.vec -> World.surface;
  huts : World.vec;
  battle_turns : float array;
  pictures : picture array;
  shapes : shape array Lazy.t;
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

let found_of = function
  | 'c' -> Ways.Clear
  | 'B' -> Ways.Blocked
  | 'D' -> Ways.Drop
  | 'E' -> Ways.Edge
  | _ -> Ways.Unseen

let way_apart_deg = 5.

let close_of text : Ways.way list option =
  let count = String.length text / 2 in
  let way i : Ways.way =
    let turn = way_apart_deg *. float_of_int (i - (count / 2)) in
    let tenths = Char.code text.[(2 * i) + 1] - Char.code '0' in
    let at = float_of_int tenths /. 10. in
    { turn; found = found_of text.[2 * i]; at }
  in
  if count = 0 then None else Some (List.init count way)

let pictures_of ~first json =
  let column key = Json.(member key json) in
  let x = numbers (column "right") and y = numbers (column "ahead") in
  let camera = numbers (column "camera") in
  let ground = Json.to_string (column "ground") in
  let some key =
    Json.(to_list (column key) |> List.map to_number_option) |> Array.of_list
  in
  let on_right = some "wall_on_right" and riverbed = some "riverbed" in
  let grass_beyond = some "grass_beyond" in
  let sights =
    Json.to_assoc (column "sights")
    |> List.concat_map (fun (name, l) ->
           sights name (Array.to_list (numbers l)))
  in
  let close =
    Json.(to_list (column "close_ahead") |> List.map to_string) |> Array.of_list
  in
  let picture i : picture =
    let shown : Shown.t =
      {
        at_ms = 0.;
        camera = camera.(i);
        ground = ground_of ground.[i];
        sights =
          List.filter_map (fun (p, s) -> if p = i then Some s else None) sights;
        walls = { on_left = None; on_right = on_right.(i) };
        riverbed = riverbed.(i);
        grass_beyond = grass_beyond.(i);
        near = None;
        gained = None;
      }
    in
    let next = if i + 1 < Array.length x then Some (first + i + 1) else None in
    {
      place = { x = x.(i); y = y.(i) };
      camera = camera.(i);
      shown;
      close = close_of close.(i);
      next;
    }
  in
  List.init (Array.length x) picture

let pictures json =
  let add (first, all) one =
    let l = pictures_of ~first one in
    (first + List.length l, l :: all)
  in
  let _, all = List.fold_left add (0, []) (Json.to_list json) in
  Array.of_list (List.concat (List.rev all))

(* {1 The ground} *)

let surface_at ~cell:size ~(corner : World.vec) ~rows ({ x; y } : World.vec) :
    World.surface =
  let cell v from = int_of_float (Float.floor ((v -. from) /. size)) in
  let i = cell y corner.y and j = cell x corner.x in
  if i < 0 || i >= Array.length rows then Open
  else if j < 0 || j >= String.length rows.(i) then Open
  else match rows.(i).[j] with '#' -> Solid | 'D' -> Over_an_edge | _ -> Open

(* {1 What lies round the player} *)

let round_deg = List.init 13 (fun i -> float_of_int ((i * 10) - 60))
let round_step = 0.15
let round_far = 4.

(* How far from here to the first of rock and edge, whichever comes first, each
   way; the other is as if far. *)
let first_of surface (from : World.vec) heading =
  let along = heading *. Float.pi /. 180. in
  let rec go far =
    let at : World.vec =
      { x = from.x +. (far *. sin along); y = from.y +. (far *. cos along) }
    in
    if far >= round_far then (round_far, round_far)
    else
      match surface at with
      | World.Solid -> (far, round_far)
      | Over_an_edge -> (round_far, far)
      | Open -> go (far +. round_step)
  in
  go round_step

(* What is near counts for more. *)
let nearness far = log (far +. 0.3)

let round surface from ~camera =
  List.concat_map
    (fun deg ->
      let rock, edge = first_of surface from (camera +. deg) in
      [ nearness rock; nearness edge ])
    round_deg
  |> Array.of_list

let shapes_of surface pictures =
  let shape number picture =
    let on_open_ground = surface picture.place = World.Open in
    match picture.close with
    | Some ways when on_open_ground ->
        let round = round surface picture.place ~camera:picture.camera in
        Some { ways; round; number }
    | Some _ | None -> None
  in
  Array.to_list pictures |> List.mapi shape |> List.filter_map Fun.id
  |> Array.of_list

let read file =
  let json = Yojson.Safe.from_file file in
  let ground = Json.member "ground" json in
  let number key = Json.(member key ground |> to_number) in
  let cell = number "cell" in
  let corner : World.vec = { x = number "right_of"; y = number "ahead_of" } in
  let rows =
    Json.(member "rows" ground |> to_list |> List.map row) |> Array.of_list
  in
  let surface = surface_at ~cell ~corner ~rows in
  let pictures = pictures (Json.member "walks" json) in
  {
    surface;
    huts = vec (Json.member "huts" json);
    battle_turns = numbers (Json.member "camera_turned_by_a_battle" json);
    pictures;
    shapes = lazy (shapes_of surface pictures);
  }

let surface t = t.surface
let huts t = t.huts
let one_of rng all = all.(Random.State.int rng (Array.length all))
let turned_by_a_battle t rng = one_of rng t.battle_turns

(* {1 The pictures} *)

(* Pictures 0.8 s apart, or 15 degrees, are equally far. *)
let apart picture (at : World.vec) ~camera =
  let turned = Sv_rules.Goal_route.wrap (picture.camera -. camera) in
  let part way unit = (way /. unit) ** 2. in
  part (World.distance picture.place at) 0.8 +. part turned 15.

let too_far = 9.
let fits look at ~camera = apart look.picture at ~camera <= too_far

let is_known t at =
  let near p = apart p at ~camera:p.camera <= too_far in
  Array.exists near t.pictures

let nearest = 6

(* A picture read wrong is mostly followed by more of them, as on a walk. *)
let goes_on = 0.9
let still_goes_on rng = Random.State.float rng 1. < goes_on

(* The nearest first. *)
let by_distance far all =
  let far = Array.map (fun one -> (far one, one)) all in
  Array.sort (fun (a, _) (b, _) -> Float.compare a b) far;
  far

let picture t rng ~after at ~camera =
  let next = Option.bind after (fun l -> l.picture.next) in
  match Option.map (Array.get t.pictures) next with
  | Some l when apart l at ~camera < 1.2 && still_goes_on rng -> l
  | _ ->
      let far = by_distance (fun p -> apart p at ~camera) t.pictures in
      snd far.(Random.State.int rng nearest)

let unlike round shape =
  let sum = ref 0. in
  Array.iteri
    (fun i far -> sum := !sum +. Float.abs (far -. shape.round.(i)))
    round;
  !sum

(* The next picture's shape will do while it is about as alike as the best 20. *)
let good_enough = 20
let near_enough = 1.3

let shape t rng ~after at ~camera =
  let round = round t.surface at ~camera in
  let far = by_distance (unlike round) (Lazy.force t.shapes) in
  let next =
    Option.bind after (fun { shape; _ } ->
        Array.find_opt (fun (_, s) -> s.number = shape.number + 1) far)
  in
  match next with
  | Some (d, s)
    when d <= near_enough *. fst far.(good_enough) && still_goes_on rng ->
      s
  | Some _ | None -> snd far.(Random.State.int rng nearest)

let look t rng ~after at ~camera =
  {
    picture = picture t rng ~after at ~camera;
    shape = shape t rng ~after at ~camera;
    facing = camera;
    at;
  }

(* No walk looked this way from here: nothing is known to be in sight. *)
let nothing_seen (shown : Shown.t) ~facing =
  {
    shown with
    camera = facing;
    sights = [];
    walls = { on_left = None; on_right = None };
    riverbed = None;
    grass_beyond = None;
  }

let shows look ~believed ~at_ms : Shown.t =
  let { picture = { shown; _ }; shape; facing; at } = look in
  let shown =
    if fits look at ~camera:facing then shown else nothing_seen shown ~facing
  in
  let from_there heading =
    Sv_rules.Goal_route.wrap (heading -. facing +. believed)
  in
  let sight (s : Shown.sight) =
    { s with left = from_there s.left; right = from_there s.right }
  in
  let { Shown.on_left; on_right } = shown.walls in
  {
    at_ms;
    gained = shown.gained;
    camera = from_there shown.camera;
    ground = shown.ground;
    sights = List.map sight shown.sights;
    walls =
      {
        on_left = Option.map from_there on_left;
        on_right = Option.map from_there on_right;
      };
    riverbed = Option.map from_there shown.riverbed;
    grass_beyond = Option.map from_there shown.grass_beyond;
    near =
      Some
        {
          at_ms;
          camera = believed;
          ways = shape.ways;
          grass = (if shown.ground = Some Grass then 1. else 0.);
        };
  }

let random_place t rng = (one_of rng t.pictures).place
