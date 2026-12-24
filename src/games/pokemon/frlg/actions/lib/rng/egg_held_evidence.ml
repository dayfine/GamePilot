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
  aim_ruled_out : bool;
}

let start ~held = { held; eggs = []; aim_ruled_out = false }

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
      |> advances

let show advances =
  if advances = [] then "none"
  else String.concat ", " (List.map string_of_int advances)

let add ~log search readings t =
  let fits = fitting search readings in
  log
    (Printf.sprintf
       "Egg RNG pickup: the save is not verified (held %04X@%d); this egg fits \
        held advances %s."
       t.held.seed t.held.advance (show fits));
  { t with eggs = fits :: t.eggs }

let fits_held t =
  match t.eggs with [] -> false | egg :: _ -> List.mem t.held.advance egg

let rule_out_aim t =
  match t.eggs with
  | egg :: _ when List.exists (( <> ) t.held.advance) egg ->
      Some { t with aim_ruled_out = true }
  | _ -> None

(* Eggs that fit [advance] and not the held frame, less those the other way. *)
let lead_on_aim t advance =
  let only a b =
    List.length
      (List.filter (fun egg -> List.mem a egg && not (List.mem b egg)) t.eggs)
  in
  only advance t.held.advance - only t.held.advance advance

(* With the aim ruled out, only the other frames are weighed, on every egg. *)
let lead t advance =
  if t.aim_ruled_out then List.length (List.filter (List.mem advance) t.eggs)
  else lead_on_aim t advance

let saved_elsewhere t =
  let needed = if t.aim_ruled_out then 1 else wrong_save_lead in
  let leads =
    List.concat t.eggs |> List.sort_uniq compare
    |> List.filter (( <> ) t.held.advance)
    |> List.map (fun a -> (lead t a, a))
    |> List.sort (fun a b -> compare b a)
  in
  match leads with
  | (best, _) :: (next, _) :: _ when best = next -> None
  | (best, advance) :: _ when best >= needed -> Some { t.held with advance }
  | _ -> None
