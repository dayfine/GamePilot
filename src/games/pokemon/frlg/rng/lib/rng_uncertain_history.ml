(* Port of RngUncertainHistory, update_history, all_equal and apply_seed_bump
   from PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp. *)

module MS = Rng_miss_search

type used = { boot_offset_ms : int; ingame_offset : int; csf_offset : float }
type attempt = { used : used; hits : MS.hit list }
type t = attempt list

let empty = []
let attempts t = t
let length = List.length
let default_max_advance_possibilities = 1
let default_advance_radius = 2
let default_seed_radius_frames = 1

type decision =
  | No_hits
  | Undetermined
  | Tie of t
  | Commit of (used * MS.hit) list

let same_state (a : MS.hit) (b : MS.hit) =
  a.seed = b.seed && a.advance = b.advance

let all_equal = function
  | [] | [ _ ] -> true
  | first :: rest -> List.for_all (same_state first) rest

(* What a hit says of the console, the same whatever the target: the C++'s
   advance minus the calibrations, and the boot offset its seed implies. *)
type key = { uncalibrated : int; boot_ms : float }

let key ~frame_ms used (h : MS.hit) =
  {
    uncalibrated = h.advance_delta - used.ingame_offset;
    boot_ms =
      float_of_int used.boot_offset_ms
      -. (float_of_int h.seed_delta_frames *. frame_ms);
  }

type radii = { advances : int; boot_ms : float; frame_ms : float }

let near r a b =
  abs (a.uncalibrated - b.uncalibrated) <= r.advances
  && Float.abs (a.boot_ms -. b.boot_ms) <= r.boot_ms

let keys r a = List.map (key ~frame_ms:r.frame_ms a.used) a.hits

(* Only one possible hit counts from each attempt. *)
let count r history k =
  List.length (List.filter (fun a -> List.exists (near r k) (keys r a)) history)

(* The C++'s loop over the distinct candidates: a higher count takes the mode
   and clears a tie; an equal one is a tie. *)
let mode r history candidates =
  let step (best, mode, tie) k =
    let c = count r history k in
    if c > best then (c, Some k, false)
    else if c = best then (best, mode, true)
    else (best, mode, tie)
  in
  match List.fold_left step (0, None, false) candidates with
  | _, Some k, false -> Some k
  | _ -> None

let seed_distance_weight = 5

let distance r a b =
  abs (a.uncalibrated - b.uncalibrated)
  + seed_distance_weight
    * int_of_float
        (Float.round (Float.abs (a.boot_ms -. b.boot_ms) /. r.frame_ms))

(* The attempt's first hit at the lowest distance to the mode, among those
   near it. *)
let closest r mode a =
  let near_hits =
    List.filter
      (fun h -> near r mode (key ~frame_ms:r.frame_ms a.used h))
      a.hits
  in
  let dist h = distance r mode (key ~frame_ms:r.frame_ms a.used h) in
  match near_hits with
  | [] -> None
  | h :: rest ->
      Some
        (List.fold_left
           (fun best h -> if dist h < dist best then h else best)
           h rest)

let commit r mode history =
  Commit
    (List.filter_map
       (fun a -> Option.map (fun h -> (a.used, h)) (closest r mode a))
       history)

let decide r t used hits =
  let history = t @ [ { used; hits } ] in
  let candidates =
    List.sort_uniq compare (List.map (key ~frame_ms:r.frame_ms used) hits)
  in
  match candidates with
  | [ only ] -> commit r only history
  | _ -> (
      match mode r history candidates with
      | None -> Tie history
      | Some m -> commit r m history)

let update ?(max_advance_possibilities = default_max_advance_possibilities)
    ?(advance_radius = default_advance_radius)
    ?(frame_ms = Rng_timings.switch.frame_duration_ms) ~force_finish t used hits
    =
  let r =
    {
      advances = advance_radius;
      boot_ms = (float_of_int default_seed_radius_frames +. 0.5) *. frame_ms;
      frame_ms;
    }
  in
  match hits with
  | [] -> No_hits
  | _
    when (not force_finish)
         && List.length hits > max_advance_possibilities
         && not (all_equal hits) ->
      Undetermined
  | _ -> decide r t used hits

let seed_bumps = [| 0; 1; -1; 2; -2 |]
let seed_bump_frames t = seed_bumps.(List.length t mod Array.length seed_bumps)
