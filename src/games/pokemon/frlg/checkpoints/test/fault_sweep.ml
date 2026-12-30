(* Each class of walk fault the console showed, injected along every FireRed
   plan route the sim walks clean (Sim_walk), one variant at a time, for the
   golden test (plan_faults.golden). Ported from the fork's
   Programs/AutoStory/PokemonFRLG_AutoStoryFaultSweep_Tests.cpp and its golden,
   sim_golden_faults.txt: per route and class, "N variants, K fail" and the
   first failing variant's outcome. A variant fails when the walk then fails or
   ends elsewhere than the clean walk; a route that fails clean, or is not
   walked, is not swept. Known failures stay in the golden: a change that fixes
   or breaks one shows as a diff.

   The classes, each deterministic, its variants enumerated from what the clean
   walk did (wild steps and turn taps sampled: {!sample_every}):
   - a wild battle on each sampled wild step (grass or water, as the planner
     marks it) in turn (the fork's LOST_TAP and
     WILD_BATTLES, which drew battles at the game's odds from seeds): once
     with its flash, seen during the hold or, on a hold's last steps, after
     its release; once with the flash missed, seen only by the battle screen,
     late;
   - every warp's fade 1500 ms late (LATE_FADE);
   - every warp's new map taking no input for 1000 ms (SLOW_FADE_IN);
   - each warp step in turn doing nothing once: the walker's hold onto it
     again must take it;
   - every warp from each warp step on doing nothing (WARP_NO_OP): the walk
     must stop there, not go on as if warped;
   - each sampled turn tap in turn dropped, the player facing the old way;
   - a wild battle on each sampled wild step with its flash and screen
     {!video_lag_ms} late, as the Switch's capture shows them: the walker,
     timing the flash as on mGBA, places a battle on a running leg a tile too
     far, and must count the leg's tiles on the screen to walk it out;
   - a wild battle on each wild step one tile before a wall the walk then
     steps up to, its flash seen only after the hold ended: the player
     stopped a tile short, and the walker must walk to the wall again before
     its next leg.
   The last two, and the missed flash, run on a screen that shows the map
   (Overworld_sim's [shows_map]), which the walker counts a hold's tiles by
   (Walked_tiles); the others on one that shows nothing there.

   Where we differ: the fork's UNSEEN_STEP read a step tap as not moved by the
   walker's screen check, which this walker does not have (it reckons a tap's
   step); the dropped turn tap stands in for a lost tap. Not ported: the
   fork's SCENE_END_POSE (a scene's end pose off by a tile: the sim does not
   play scenes) and DARK_CAVE (no dark cave on the sim). *)

module Sim = Frlg_overworld_fixtures.Overworld_sim
module Frlg_world = Frlg_overworld_fixtures.Frlg_world

(* How much later than the sim's usual a late fade ends, and how long a slow
   fade-in takes no input: the fork's LATE_FADE and SLOW_FADE_IN. *)
let late_fade_ms = 1500
let slow_fade_in_ms = 1000

(* How much later than on mGBA the Switch's capture shows a battle's flash
   (its video lag). *)
let video_lag_ms = 200

(* How long after a hold ends the flash of a battle seen after it shows:
   past the walker's watch after a hold (Walk_interrupts.flash_watch_ms). *)
let after_hold_ms = 700

(* What the clean walk did that faults hook onto, in order. *)
type counts = {
  wild_steps : string list;  (** Where each wild step landed. *)
  before_wall : int list;
      (** The wild steps (numbered from 1 as [wild_steps]) onto a tile the walk
          left by a step up to a wall. *)
  warp_steps : int;
  turn_taps : int;
  extra : Extra_faults.extra_counts;
}

(* The faults of a walk that keeps its steps in [steps], latest first. *)
let counting steps =
  {
    Sim.no_faults with
    step =
      (fun _ s ->
        steps := s :: !steps;
        Sim.Walks);
  }

(* The wild steps, numbered from 1, after which the walk steps on the same
   way up to a wall: the next press that way goes nowhere. *)
let wild_before_wall world steps =
  let rec go k acc = function
    | (s : _ Grid_planning.Leg.step) :: (next :: _ as rest) when s.wild ->
        let walls =
          next.facing = s.facing
          && Frlg_overworld.Frlg_steps.press world next.next next.facing = None
        in
        go (k + 1) (if walls then k :: acc else acc) rest
    | (s : _ Grid_planning.Leg.step) :: rest ->
        go (if s.wild then k + 1 else k) acc rest
    | [] -> List.rev acc
  in
  go 1 [] steps

(* A walk with a wild battle, of [battle], on its [k]th wild step. *)
let battle_on battle k =
  let seen = ref 0 in
  {
    Sim.no_faults with
    step =
      (fun _ (s : _ Grid_planning.Leg.step) ->
        if s.wild then incr seen;
        if s.wild && !seen = k then battle else Sim.Walks);
  }

(* What a variant must come to. *)
type expect =
  | Same  (** The clean walk's end. *)
  | Stops_at_warp  (** A failure at the dead warp, not a walk on. *)

type fault_class = {
  name : string;
  expect : expect;
  shows_map : bool;  (** The walker counts holds on the screen. *)
  variants : counts -> (string * (unit -> Sim.faults)) list;
}

let each n f = List.init n (fun i -> f (i + 1))

(* The wild steps and turn taps sampled, for CI's time: every
   [sample_every]th from the first, and the last, where a walk ends. The full
   sweep took minutes on CI. The flash seen late, walked on a screen the
   walker counts by (slower), samples every [late_sample_every]th. *)
let sample_every = 3
let late_sample_every = 6
let sampled ~every n k = (k - 1) mod every = 0 || k = n

let each_sampled ?(every = sample_every) n f =
  List.filter (sampled ~every n) (List.init n succ) |> List.map f

let wild_battles ?(shows_map = false) ?(seen_late_ms = 0) ?every name battle =
  {
    name;
    expect = Same;
    shows_map;
    variants =
      (fun c ->
        let places = Array.of_list (List.rev c.wild_steps) in
        each_sampled ?every (Array.length places) (fun k ->
            ( Printf.sprintf "wild step %d (%s)" k places.(k - 1),
              fun () ->
                { (battle_on battle k) with battle_seen_late_ms = seen_late_ms }
            )));
  }

let after_hold_to_wall =
  {
    name = "wild battle seen after a hold to a wall";
    expect = Same;
    shows_map = true;
    variants =
      (fun c ->
        let places = Array.of_list (List.rev c.wild_steps) in
        List.map
          (fun k ->
            ( Printf.sprintf "wild step %d (%s)" k places.(k - 1),
              fun () -> battle_on (Sim.Wild_battle_after_hold after_hold_ms) k
            ))
          c.before_wall);
  }

let every_warp name faults =
  {
    name;
    expect = Same;
    shows_map = false;
    variants =
      (fun c ->
        if c.warp_steps = 0 then [] else [ ("every warp", fun () -> faults) ]);
  }

let classes =
  [
    wild_battles "wild battle" Sim.Wild_battle;
    wild_battles ~shows_map:true "wild battle, flash missed"
      Sim.Wild_battle_flash_missed;
    every_warp "late warp fade" { Sim.no_faults with late_fade_ms };
    every_warp "slow fade-in after every warp"
      { Sim.no_faults with fade_in_ms = slow_fade_in_ms };
    {
      name = "warp no-op once";
      expect = Same;
      shows_map = false;
      variants =
        (fun c ->
          each c.warp_steps (fun k ->
              ( Printf.sprintf "warp step %d" k,
                fun () ->
                  {
                    Sim.no_faults with
                    warp = (fun n -> if n = k then Sim.Dead_warp else Sim.Warps);
                  } )));
    };
    {
      name = "warp no-op";
      expect = Stops_at_warp;
      shows_map = false;
      variants =
        (fun c ->
          each c.warp_steps (fun k ->
              ( Printf.sprintf "every warp from warp step %d" k,
                fun () ->
                  {
                    Sim.no_faults with
                    warp =
                      (fun n -> if n >= k then Sim.Dead_warp else Sim.Warps);
                  } )));
    };
    {
      name = "dropped turn tap";
      expect = Same;
      shows_map = false;
      variants =
        (fun c ->
          each_sampled c.turn_taps (fun k ->
              ( Printf.sprintf "turn tap %d" k,
                fun () ->
                  { Sim.no_faults with drops_turn_tap = (fun n -> n = k) } )));
    };
    wild_battles ~shows_map:true ~seen_late_ms:video_lag_ms
      ~every:late_sample_every "wild battle, flash seen late" Sim.Wild_battle;
    after_hold_to_wall;
    {
      name = Extra_faults.map_seam_class_name;
      expect = Same;
      shows_map = true;
      variants = (fun c -> Extra_faults.map_seam_variants c.extra);
    };
    {
      name = Extra_faults.door_overshoot_class_name;
      expect = Same;
      shows_map = false;
      variants = (fun c -> Extra_faults.door_overshoot_variants c.extra);
    };
  ]

let passes expect ~clean outcome =
  match (expect, outcome) with
  | Same, _ -> outcome = clean
  | Stops_at_warp, Sim_walk.Failed why ->
      String.starts_with ~prefix:"no_warp_fade" why
  | Stops_at_warp, _ -> false

(* The clean walk of [planned], with what it did that faults hook onto. *)
let clean_walk (planned : Sim_walk.planned) =
  let steps = ref [] in
  let outcome, (sim : Sim.t) = Sim_walk.walk ~faults:(counting steps) planned in
  let place_text = Frlg_world.place_text planned.world in
  let steps = List.rev !steps in
  let wild = List.filter (fun (s : _ Grid_planning.Leg.step) -> s.wild) steps in
  ( outcome,
    {
      wild_steps =
        List.rev_map
          (fun (s : _ Grid_planning.Leg.step) -> place_text s.next)
          wild;
      before_wall = wild_before_wall planned.world steps;
      warp_steps = sim.warp_steps;
      turn_taps = sim.turn_taps;
      extra = Extra_faults.collect planned sim;
    },
    steps )

let sweep_line ~clean counts planned fault =
  let variants = fault.variants counts in
  let failures =
    List.filter_map
      (fun (name, faults) ->
        let outcome, _ =
          Sim_walk.walk ~faults:(faults ()) ~shows_map:fault.shows_map planned
        in
        if passes fault.expect ~clean outcome then None else Some (name, outcome))
      variants
  in
  let first =
    match failures with
    | [] -> ""
    | (name, outcome) :: _ ->
        Printf.sprintf "; first: %s: %s" name (Sim_walk.outcome_text outcome)
  in
  ( Printf.sprintf "%s: %d variants, %d fail%s" fault.name
      (List.length variants) (List.length failures) first,
    (fault.name, List.length variants, List.length failures) )

(* The clean walk's outcome of a route planned as [planned], the sweep's lines
   for each class with variants, per-class tallies, and clean-walk steps. *)
let sweep planned =
  let clean, counts, steps = clean_walk planned in
  match clean with
  | Sim_walk.Walked _ ->
      let lines = List.map (sweep_line ~clean counts planned) classes in
      let shown =
        List.filter_map
          (fun (line, (_, n, _)) -> if n > 0 then Some line else None)
          lines
      in
      let sight_line, sight_tally =
        Trainer_sight_check.sweep_entry planned steps
      in
      let shown = shown @ Option.to_list sight_line in
      (clean, shown, List.map snd lines @ [ sight_tally ], steps)
  | _ -> (clean, [], [], steps)

let all_class_names =
  List.map (fun (c : fault_class) -> c.name) classes
  @ [ Trainer_sight_check.class_name; Repel_budget.class_name ]

(* Per class over every route swept: variants, failures, routes failing. *)
let totals tallies =
  List.map
    (fun name ->
      let mine =
        List.filter_map
          (fun (n_name, n, k) -> if n_name = name then Some (n, k) else None)
          tallies
      in
      let sum f = List.fold_left (fun acc x -> acc + f x) 0 mine in
      Printf.sprintf "== %s: %d variants, %d fail, on %d route events" name
        (sum fst) (sum snd)
        (List.length (List.filter (fun (_, k) -> k > 0) mine)))
    all_class_names
