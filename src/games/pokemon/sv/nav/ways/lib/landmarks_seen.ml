module Names = Map.Make (String)

type reading = { sight : Way_shown.sight; at_ms : float }

type seen = {
  recent : reading list;  (** newest first *)
  surely : (Way_shown.sight * float) option;
      (** by enough readings, and the last time it was *)
}

type t = seen Names.t

let nothing = Names.empty

(* A landmark counts as seen once three pictures of the last second show it, in a
   row or not. One read wrong is then outvoted, as the middle place is taken. *)
let recent_ms = 1_000.
let least_readings = 3

(* The huts go unread for up to 6.5 s on recorded walks that run to them. *)
let kept_ms = 10_000.

(* Its middle place, if these are enough. *)
let middle_of recent landmark : Way_shown.sight option =
  if List.length recent < least_readings then None
  else
    let end_ of_sight =
      Landmark_lead.middle (List.map (fun r -> of_sight r.sight) recent)
    in
    match (end_ (fun s -> s.Way_shown.left), end_ (fun s -> s.right)) with
    | Some left, Some right -> Some { landmark; left; right }
    | None, _ | _, None -> None

let read ~at_ms t (sight : Way_shown.sight) =
  let name = sight.landmark in
  let before = Names.find_opt name t in
  let earlier = Option.fold ~none:[] ~some:(fun s -> s.recent) before in
  let fresh r = at_ms -. r.at_ms <= recent_ms in
  let recent = { sight; at_ms } :: List.filter fresh earlier in
  let surely =
    match middle_of recent name with
    | Some middle -> Some (middle, at_ms)
    | None -> Option.bind before (fun s -> s.surely)
  in
  Names.add name { recent; surely } t

let look t (look : Way_shown.t) =
  List.fold_left (read ~at_ms:look.at_ms) t look.sights

let within ms t leg ~at_ms =
  let sight name =
    match Option.bind (Names.find_opt name t) (fun s -> s.surely) with
    | Some (sight, seen_ms) when at_ms -. seen_ms <= ms -> Some sight
    | Some _ | None -> None
  in
  Landmark_lead.toward leg ~sight

let lead t leg ~at_ms = within kept_ms t leg ~at_ms
let shows t leg ~at_ms = Option.is_some (within recent_ms t leg ~at_ms)
