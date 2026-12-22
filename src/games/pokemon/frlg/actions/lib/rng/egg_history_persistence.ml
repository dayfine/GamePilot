(* GamePilot's own: the fork's EggRng (PokemonFRLG_EggRng.cpp) keeps its
   calibration histories in memory for one program run. *)

module EH = Frlg_rng.Egg_calibration_histories
module Store = Frlg_rng.Egg_calibration_store
module C = Frlg_rng.Switch_rng_calibration

type t = {
  path : string option;
  console_id : string;
  saved_entry : C.entry option;
  target : Store.target;
}

let make (p : Rng_miss_calibration.persistence) ~compatibility
    (egg : Frlg_rng.Egg_target.t) =
  let { Frlg_rng.Egg_target.held; pickup; _ } = egg in
  {
    path = p.path;
    console_id = p.console_id;
    saved_entry = p.saved_entry;
    target =
      {
        held = { seed = held.seed; advance = held.advance };
        pickup = { seed = pickup.seed; advance = pickup.advance };
        compatibility;
      };
  }

let side_name : EH.frame -> string = function
  | Held -> "held"
  | Pickup -> "pickup"

let describe f (h : EH.t) =
  let c = h.calibrations in
  Printf.sprintf
    "Egg RNG: %s calibration history from earlier runs: %d %s hits, %d wild \
     hits, %d uncertain attempts; seed offset %+.1f frames, csf %+.1f, in-game \
     %+.1f."
    (side_name f)
    (List.length (EH.frame h f).entries)
    (side_name f)
    (List.length h.wild.entries)
    (List.length h.egg_uncertain.attempts)
    c.seed_offset c.csf_offset c.ingame_offset

let saved t f =
  match t with
  | Some { saved_entry = Some (e : C.entry); target; _ } ->
      Store.find e.egg_histories target f
  | _ -> None

let load ~log t f ~initial =
  let saved = saved t f in
  Option.map
    (fun side ->
      let h = Store.restore side f ~initial in
      log (describe f h);
      h)
    saved

let save ~log t f h =
  Option.iter
    (fun t ->
      match
        C.record_egg_side ?path:t.path ~console_id:t.console_id t.target f h
      with
      | Ok _ -> ()
      | Error e -> log ("Egg RNG: could not save the calibration history: " ^ e))
    t
