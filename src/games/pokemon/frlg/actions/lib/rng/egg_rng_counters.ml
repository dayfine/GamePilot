(* The egg RNG's watch counters. GamePilot's own: the fork's EggRng
   (PokemonFRLG_EggRng.cpp) only logs its progress and calibrations. *)

module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories

type step =
  | Held_reset
  | Held_step_out
  | Held_egg_check
  | Held_seed_check
  | Held_save
  | Held_test_pickup
  | Held_hatch
  | Held_egg_search
  | Pickup_reset
  | Pickup_timed_pickup
  | Pickup_seed_check
  | Pickup_hatch
  | Pickup_star_check
  | Pickup_save
  | Pickup_egg_search

let held_steps =
  [
    Held_reset;
    Held_step_out;
    Held_egg_check;
    Held_seed_check;
    Held_save;
    Held_test_pickup;
    Held_hatch;
    Held_egg_search;
  ]

let pickup_steps =
  [
    Pickup_reset;
    Pickup_timed_pickup;
    Pickup_seed_check;
    Pickup_hatch;
    Pickup_star_check;
    Pickup_save;
    Pickup_egg_search;
  ]

let step_name = function
  | Held_reset | Pickup_reset -> "reset"
  | Held_step_out -> "step out"
  | Held_egg_check -> "egg check"
  | Held_seed_check | Pickup_seed_check -> "pond seed check"
  | Held_save -> "save"
  | Held_test_pickup -> "test egg pickup"
  | Held_hatch | Pickup_hatch -> "hatch ride"
  | Held_egg_search | Pickup_egg_search -> "egg search"
  | Pickup_timed_pickup -> "timed pickup"
  | Pickup_star_check -> "star check"
  | Pickup_save -> "save (shiny)"

(* The plans' numbers: 02 is the held phase, 03 the pickup. *)
let held_phase = 2
let pickup_phase = 3

let step_label step =
  let phase, steps =
    if List.mem step held_steps then (held_phase, held_steps)
    else (pickup_phase, pickup_steps)
  in
  let n = Option.value ~default:0 (List.find_index (( = ) step) steps) + 1 in
  Printf.sprintf "%d.%d/%d %s" phase n (List.length steps) (step_name step)

type progress = {
  step : step;
  attempt : int * int;
  target : H.state;
  last_seed : int option;
  last_advance : int option;
  seed_window : int list * int;
  hatch_steps : int option;
}

let counter = Wire.Watch.counter
let frame (s : H.state) = Printf.sprintf "seed %04X adv %d" s.seed s.advance

let last_seed ~target = function
  | None -> []
  | Some seed ->
      let verdict = if seed = target then "target" else "wrong" in
      [ counter "last seed" (Printf.sprintf "%s %04X" verdict seed) ]

let calibrations (c : H.calibrations) =
  [
    counter "seed offset" (Printf.sprintf "%+.1f frames" c.seed_offset);
    counter "csf offset" (Printf.sprintf "%+.1f" c.csf_offset);
    counter "in-game offset" (Printf.sprintf "%+.1f" c.ingame_offset);
  ]

let signed n = if n = 0 then "0" else Printf.sprintf "%+d" n

let off_by ~seed_window:(seeds, position) ~(target : H.state) ~last_seed
    ~last_advance =
  let seed =
    match last_seed with
    | None -> "seed ?"
    | Some s when s = target.seed -> "seed 0"
    | Some s -> (
        match List.find_index (( = ) s) seeds with
        | Some i -> Printf.sprintf "seed %s (%04X)" (signed (i - position)) s
        | None -> Printf.sprintf "seed ? (%04X)" s)
  in
  let adv =
    Option.fold ~none:"adv ?"
      ~some:(fun a -> "adv " ^ signed (a - target.advance))
      last_advance
  in
  seed ^ ", " ^ adv

let found_advance = function
  | (h : H.state) :: _ as hits when H.all_equal hits -> Some h.advance
  | _ -> None

let hatch_steps = function
  | None -> []
  | Some n -> [ counter "hatch steps" (string_of_int n) ]

let common ~side p ~(hits : H.t) (h : EH.t) =
  let n, total = p.attempt in
  [
    counter "phase" (step_label p.step);
    counter (side ^ " off by")
      (off_by ~seed_window:p.seed_window ~target:p.target ~last_seed:p.last_seed
         ~last_advance:p.last_advance);
    counter "attempt" (Printf.sprintf "%d/%d" n total);
    counter (side ^ " target") (frame p.target);
  ]
  @ last_seed ~target:p.target.seed p.last_seed
  @ [ counter (side ^ " hits") (string_of_int (List.length hits.entries)) ]
  @ calibrations h.calibrations
  @ hatch_steps p.hatch_steps

let held p ~not_held ~hit (h : EH.t) =
  common ~side:"held" p ~hits:h.held h
  @ [
      counter "no egg in a row" (string_of_int not_held);
      counter "held frame hit" (if hit then "yes" else "no");
    ]

let pickup p ~held (h : EH.t) =
  common ~side:"pickup" p ~hits:h.pickup h
  @ [ counter "held frame" (frame held) ]

let boot_offset ms = counter "boot offset" (Printf.sprintf "%+d ms" ms)
