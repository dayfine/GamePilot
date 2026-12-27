type t = { deg : float; side : float; clear_since : float option }

(* Few and apart: a walk changes its turn by 15 degrees at least. *)
let step_deg = 15.
let steps = 3
let sizes = List.init steps (fun i -> step_deg *. float_of_int (i + 1))
let widest = List.fold_left Float.max 0. sizes

(* The own way must be this much clearer than needed to end a dodge, and a
   held turn this much too near to be given up: the places read from two
   pictures differ by about that. *)
let slack = 0.1

type room = float -> float
type order = held:float -> float list -> float list

let least ~by turns =
  let sorted = List.stable_sort (fun a b -> compare (by a) (by b)) turns in
  List.nth_opt sorted 0

let clear ~room = List.filter (fun deg -> room deg >= 0.)

(* The smallest turn, behind a walking Pokémon rather than in front of it, on
   the side with more room. *)
let smallest ~room ~in_front turns =
  least ~by:(fun deg -> (in_front deg, Float.abs deg, -.room deg)) turns

let widest_room ~room turns = least ~by:(fun deg -> -.room deg) turns

let first_of ways =
  List.fold_left (fun got way -> if got = None then way () else got) None ways

let both = List.concat_map (fun deg -> [ -.deg; deg ]) sizes

(* Past several no one turn is clear, or not for long: the turn with the best
   way on after it, straight on between two as well. *)
let past_them held ~through =
  let held = Option.fold ~none:0. ~some:(fun t -> t.deg) held in
  List.nth_opt (through ~held (0. :: both)) 0

let start ~own_way ~room ~in_front =
  first_of
    [
      (fun () -> smallest ~room ~in_front (clear ~room both));
      (fun () -> widest_room ~room both);
    ]
  |> Option.to_list
  |> List.find_opt (fun deg -> room deg > own_way)

(* A way with this little room or less meets the Pokémon: the clearance is 0.6,
   so it passes 0.3 from it at most. *)
let meets = -0.3

(* The other side's way must have this much more room than the best of the held
   side: a Pokémon almost straight ahead leaves the sides nearly even, and the
   places read differ by about 0.1 to 0.2 from picture to picture. *)
let other_side_better = 0.5

(* The clear way to the other side, when a battle waits on every way of the held
   one, by a Pokémon in sight, and the other is better by the margin. *)
let to_other_side own ~room ~in_sight ~in_front =
  let most = widest_room ~room own |> Option.fold ~none:0. ~some:room in
  let blocked = List.for_all (fun deg -> in_sight deg <= meets) own in
  let better deg = room deg >= Float.max 0. (most +. other_side_better) in
  if not blocked then None
  else List.map Float.neg own |> List.filter better |> smallest ~room ~in_front

(* Less room than any Pokémon leaves, even run into: ground not to run on, which
   is worse than a battle. *)
let onto_ground = -1.

let off_the_ground ~room =
  widest_room ~room (0. :: both)
  |> Option.to_list
  |> List.find_opt (fun deg -> room deg > onto_ground)

let more_room_than held ~room deg =
  if room deg > room held +. slack then deg else held

(* The held turn while it is clear enough; else a clear one on its own side,
   wider before less wide; else a clear one to the other side, when that is much
   better; else, when all of its own side run onto ground, whichever does not;
   else the own side's with the most room. *)
let on_its_side { deg = held; side = on; _ } ~room ~in_sight ~in_front =
  let side deg = Float.copy_sign deg on in
  let wider, narrower =
    List.partition (fun deg -> deg > held *. Float.copy_sign 1. on) sizes
  in
  let own = List.map side sizes in
  let clear_of sizes () =
    smallest ~room ~in_front (clear ~room (List.map side sizes))
  in
  if room held >= -.slack then Some held
  else
    first_of
      [
        clear_of wider;
        clear_of narrower;
        (fun () -> to_other_side own ~room ~in_sight ~in_front);
        (fun () ->
          if List.exists (fun deg -> room deg > onto_ground) own then None
          else off_the_ground ~room);
        (fun () ->
          widest_room ~room own |> Option.map (more_room_than held ~room));
      ]

(* Straight on from the start, between several, a dodge has no side yet. *)
let go_on t ~own_way ~room ~in_sight ~in_front =
  if t.side <> 0. then on_its_side t ~room ~in_sight ~in_front
  else if room t.deg >= -.slack then Some t.deg
  else Some (start ~own_way ~room ~in_front |> Option.value ~default:t.deg)

(* A Pokémon beside the walk leaves the picture before it is passed, and one
   far off is read now nearer, now farther: ended sooner, a dodge would be made
   again, maybe to the other side. *)
let passed_ms = 1000.

let waited t ~t_ms =
  let since = Option.value t.clear_since ~default:t_ms in
  if t_ms -. since >= passed_ms then None
  else Some { t with clear_since = Some since }

let held_on t ~t_ms ~own_way =
  if own_way < slack then Some { t with clear_since = None } else waited t ~t_ms

(* Straight on between two, a dodge keeps the side it had. *)
let turned_to held deg =
  let side =
    if deg <> 0. then deg else Option.fold ~none:0. ~some:(fun t -> t.side) held
  in
  { deg; side; clear_since = None }

let turned held ~own_way ~room ~in_sight ~in_front ~through =
  match (through, held) with
  | Some through, _ -> past_them held ~through
  | None, None -> start ~own_way ~room ~in_front
  | None, Some t -> go_on t ~own_way ~room ~in_sight ~in_front

let next_turn held ~t_ms ~own_way ~room ~in_sight ~in_front ~through =
  let turned () =
    turned held ~own_way ~room ~in_sight ~in_front ~through
    |> Option.map (turned_to held)
  in
  match held with
  | None -> if own_way >= 0. then None else turned ()
  | Some t -> (
      match held_on t ~t_ms ~own_way with
      | Some { clear_since = None; _ } -> turned ()
      | waiting -> waiting)

(* On a new line the turn that runs the same way may be wider than any made. *)
let at_widest deg = Float.max (-.widest) (Float.min widest deg)
let turn t ~restarted = at_widest (t.deg -. restarted)

let next held ~restarted ~t_ms ~own_way ~room ~in_sight ~in_front ~through =
  let from_line t = { t with deg = turn t ~restarted } in
  next_turn
    (Option.map from_line held)
    ~t_ms ~own_way ~room ~in_sight ~in_front ~through
  |> Option.map (fun t -> { t with deg = t.deg +. restarted })
