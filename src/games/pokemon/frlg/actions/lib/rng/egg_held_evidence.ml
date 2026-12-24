(* GamePilot's own, beside EggRng::pickup_frame_check (PokemonFRLG_EggRng.cpp):
   the fork's held check has confirmed the save before its pickup starts. *)

module H = Frlg_rng.Rng_calibration_history
module EM = Frlg_rng.Egg_miss_search
module Refine = Egg_calibration_refine

(* One egg fits several nearby frames by chance; three rarely agree on one. *)
let wrong_save_lead = 3

type t = {
  held : H.state;
  eggs : int list list;  (** The held advances each egg fits, newest first. *)
  on_aim : EM.hit list;  (** The newest egg's pairs on the held frame. *)
  ruled_out_by : int list option;
      (** The held advances of the egg that ruled the aim out. *)
}

type plain_hit = Unproven | Only_aim_fits | Aim_ruled_out of t

let start ~held = { held; eggs = []; on_aim = []; ruled_out_by = None }

let missed_line (held : H.state) (best : EM.hit) =
  Printf.sprintf
    "Egg RNG pickup: the egg's PID low half fits held %04X@%d, not the target \
     %04X@%d: if the save missed the held frame, the target pickup cannot \
     hatch the shiny."
    best.held.seed best.held.advance held.seed held.advance

let warn ~log held (pairs : EM.hit list) =
  match pairs with
  | best :: _
    when not (List.exists (fun (h : EM.hit) -> H.state_of h.held = held) pairs)
    ->
      log (missed_line held best)
  | _ -> ()

let advances pairs =
  List.map (fun (h : EM.hit) -> h.held.advance) pairs |> List.sort_uniq compare

(* A pair must show in every reading of the egg, so each Rare Candy level
   leaves fewer held advances. *)
let fitting (search : Refine.search) = function
  | [] -> []
  | first :: later ->
      List.fold_left
        (fun pairs obs -> Refine.narrow search obs pairs)
        (search.pairs first) later

let show advances =
  if advances = [] then "none"
  else String.concat ", " (List.map string_of_int advances)

let add ~log search readings t =
  let pairs = fitting search readings in
  let fits = advances pairs in
  let on_aim (h : EM.hit) = H.state_of h.held = t.held in
  log
    (Printf.sprintf
       "Egg RNG pickup: the save is not verified (held %04X@%d); this egg fits \
        held advances %s."
       t.held.seed t.held.advance (show fits));
  { t with eggs = fits :: t.eggs; on_aim = List.filter on_aim pairs }

let fits_held t =
  match t.eggs with [] -> false | egg :: _ -> List.mem t.held.advance egg

(* A pair left on the aim that is not shiny is a pickup beside the target: a
   plain egg there is an ordinary miss. *)
let plain_hit t =
  let shiny (h : EM.hit) = h.shiny <> Frlg_rng.Pokemon_generation.Normal in
  match t.eggs with
  | egg :: _ when t.on_aim <> [] && List.for_all shiny t.on_aim ->
      if List.exists (( <> ) t.held.advance) egg then
        Aim_ruled_out { t with ruled_out_by = Some egg }
      else Only_aim_fits
  | _ -> Unproven

(* Eggs that fit [advance] and not the held frame, less those the other way. *)
let lead_on_aim t advance =
  let only a b =
    List.length
      (List.filter (fun egg -> List.mem a egg && not (List.mem b egg)) t.eggs)
  in
  only advance t.held.advance - only t.held.advance advance

(* With the aim ruled out, the other frames are ranked by every egg they fit. *)
let lead t advance =
  if t.ruled_out_by = None then lead_on_aim t advance
  else List.length (List.filter (List.mem advance) t.eggs)

(* Eggs that fit the aim and not [advance] still speak against [advance] once
   the aim is ruled out: the reading that ruled it out may be the wrong one. *)
let saved_elsewhere t =
  let needed, frames =
    match t.ruled_out_by with
    | Some egg -> (1, List.filter (fun a -> lead_on_aim t a >= 0) egg)
    | None -> (wrong_save_lead, List.concat t.eggs)
  in
  let leads =
    List.sort_uniq compare frames
    |> List.filter (( <> ) t.held.advance)
    |> List.map (fun a -> (lead t a, a))
    |> List.sort (fun a b -> compare b a)
  in
  match leads with
  | (best, _) :: (next, _) :: _ when best = next -> None
  | (best, advance) :: _ when best >= needed -> Some { t.held with advance }
  | _ -> None
