module World = Meadow_world

type t = {
  min_clear : float;
  deg_turned : float;
  max_turn : float;
  side_switches : int;
  first_turn_range : float option;
  far_turns : int;
}

(* A turn started with no wild Pokémon nearer than this is one for a far one. *)
let far_s = 4.

(* A turn smaller than this is holding straight. *)
let straight_deg = 1.

let quiet =
  {
    min_clear = Float.infinity;
    deg_turned = 0.;
    max_turn = 0.;
    side_switches = 0;
    first_turn_range = None;
    far_turns = 0;
  }

let nearest_wild (w : World.t) =
  List.fold_left
    (fun best (t : World.thing) ->
      if World.wild t then Float.min best (World.distance t.at w.player)
      else best)
    Float.infinity w.things

let find key line =
  let n = String.length key and m = String.length line in
  let rec at i =
    if i + n > m then None
    else if String.sub line i n = key then Some (i + n)
    else at (i + 1)
  in
  at 0

let number_at line i =
  let rec stop j =
    if j < String.length line && String.contains "-0123456789." line.[j] then
      stop (j + 1)
    else j
  in
  float_of_string_opt (String.sub line i (stop i - i))

let turn_of line =
  match find "turning " line with
  | Some i -> number_at line i
  | None -> Option.bind (find "running from it at " line) (number_at line)

let turned s ~held ~deg ~range =
  let starts = Float.abs held < straight_deg && Float.abs deg >= straight_deg in
  {
    s with
    deg_turned = s.deg_turned +. Float.abs (deg -. held);
    max_turn = Float.max s.max_turn (Float.abs deg);
    side_switches = (s.side_switches + if held *. deg < 0. then 1 else 0);
    first_turn_range =
      (match s.first_turn_range with
      | None when starts -> Some range
      | kept -> kept);
    far_turns = (s.far_turns + if starts && range > far_s then 1 else 0);
  }

let passed s w =
  { s with min_clear = Float.min s.min_clear (nearest_wild w -. World.touch) }

let is_turn line =
  let has sub =
    let n = String.length sub and m = String.length line in
    let rec at i = i + n <= m && (String.sub line i n = sub || at (i + 1)) in
    at 0
  in
  has "turning" || has "running from it"
