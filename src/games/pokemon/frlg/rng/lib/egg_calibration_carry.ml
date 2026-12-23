(* The timing offsets one egg target's hits teach the next. *)

module H = Rng_calibration_history
module Store = Egg_calibration_store

let side_of (s : Store.saved) :
    Egg_calibration_histories.frame -> H.state * Store.side option = function
  | Held -> (s.target.held, s.held_side)
  | Pickup -> (s.target.pickup, s.pickup_side)

let mean_seed_offset entries =
  let sum =
    List.fold_left
      (fun sum ((c : H.calibrations), _) -> sum +. c.seed_offset)
      0. entries
  in
  sum /. float_of_int (List.length entries)

(* CSF and in-game offsets add up to one delay; the last hit's reset says how
   to split it. *)
let of_hits (aim : H.state) (h : H.t) =
  let total = H.advances_calibration h ~advances:aim.advance in
  let of_last ((last : H.calibrations), _) =
    {
      Rng_timings.seed_offset = mean_seed_offset h.entries;
      csf_offset = last.csf_offset;
      ingame_offset = total -. last.csf_offset;
    }
  in
  List.nth_opt (List.rev h.entries) 0 |> Option.map of_last

let teaches (target : Store.target) (s : Store.saved) =
  s.target <> target && s.target.compatibility = target.compatibility

let offsets (store : Store.t) target frame =
  List.find_map
    (fun (s : Store.saved) ->
      match side_of s frame with
      | aim, Some side when teaches target s -> of_hits aim side.history
      | _ -> None)
    store
