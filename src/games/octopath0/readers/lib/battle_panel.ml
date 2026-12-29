type t = { acting_row : int option; fallen : Party_place.t list }

(* Where a bar's left end is in the top row, and how far left it moves when its
   row acts; rows are [pitch] apart. *)
type strip = { at : Switch.Native_box.t; acting_dx : int }

let front = { at = { x = 1522; y = 101; w = 5; h = 3 }; acting_dx = -30 }
let back = { at = { x = 1716; y = 96; w = 6; h = 2 }; acting_dx = -30 }
let pitch = 135
let strip = function Party_place.Front -> front | Back -> back

type state = Resting | Acting

let id (p : Party_place.t) state =
  Printf.sprintf "octopath0.battle_panel.%s.%d.%s"
    (match p.side with Front -> "front" | Back -> "back")
    p.row
    (match state with Resting -> "resting" | Acting -> "acting")

let box (p : Party_place.t) state =
  let s = strip p.side in
  let dx = match state with Resting -> 0 | Acting -> s.acting_dx in
  Switch.Native_box.shifted ~dx ~dy:(p.row * pitch) s.at

let probes ~picture =
  let bar p state =
    Switch.Box_color.probe ~picture ~id:(id p state) (box p state)
  in
  List.concat_map (fun p -> bar p Resting @ bar p Acting) Party_place.all

type colour = {
  green_over : float;  (** green over red and over blue *)
  green_least : float;
  red_over : float;
  red_least : float;
  yellow_over : float;
  yellow_least : float;
  dark_most : float;
  dark_spread : float;
  sliver_most : float;
}

(* A bar fading in is a green 28 over red, a lit one at least 35 over. A capture
   tinted red or blue brings a lit bar into that gap: the panel is then not
   read, never misread (test_scenes.ml). *)
let limits =
  {
    green_over = 30.;
    green_least = 105.;
    red_over = 80.;
    red_least = 120.;
    yellow_over = 70.;
    yellow_least = 130.;
    dark_most = 45.;
    dark_spread = 12.;
    sliver_most = 90.;
  }

let lit ({ r; g; b } : Wire.rgb) =
  let l = limits in
  (g -. r > l.green_over && g -. b > l.green_over && g > l.green_least)
  || (r -. g > l.red_over && r > l.red_least)
  || (Float.min r g -. b > l.yellow_over && r > l.yellow_least)

let dark ({ r; g; b } : Wire.rgb) =
  let most = Float.max r (Float.max g b)
  and least = Float.min r (Float.min g b) in
  most <= limits.dark_most && most -. least <= limits.dark_spread

(* A few HP leave a bar narrower than its box: too dim for a lit one, brighter
   than an empty one. *)
let sliver ({ r; g; b } : Wire.rgb) =
  Float.max r (Float.max g b) <= limits.sliver_most

let mean m p state =
  Option.map
    (fun (s : Switch.Solid_color.stats) -> s.mean)
    (Switch.Box_color.read m (id p state))

type bar = Lit | Sliver | Down | Unread

let bar m p =
  let is test state = Option.fold ~none:false ~some:test (mean m p state) in
  if is lit Resting || is lit Acting then Lit
  else if is dark Resting then Down
  else if is sliver Resting then Sliver
  else Unread

let acts m row =
  Option.fold ~none:false ~some:lit
    (mean m { row; side = Party_place.Front } Acting)

let read m =
  let bars = List.map (fun p -> (p, bar m p)) Party_place.all in
  let is state (_, b) = b = state in
  let count state = List.length (List.filter (is state) bars) in
  if count Unread > 0 || count Lit <= count Sliver then None
  else
    Some
      {
        acting_row =
          List.find_opt (acts m) (List.init (List.length bars / 2) Fun.id);
        fallen = List.map fst (List.filter (is Down) bars);
      }
