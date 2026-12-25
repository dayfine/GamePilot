(* The time limits a loaded plan's RNG hunts get (Frlg_actions.Hunt_time_limit)
   on both load paths: a series' (Plan_dir.load_plan) and `gamepilot run
   PLAN`'s (Plan_command.load_plan). The plans are written here, to a temporary
   folder, one hunt each, but for the repo's own in [own_plans]. No fakes:
   nothing here touches a daemon. *)

open OUnit2
open Matchers
open Frlg_series
module Plan = Pokemon_engine.Plan

let id = "01-hunt"

(* Each event's id and limit, a branch's arms after it. *)
let rec limits (e : Plan.event) =
  (e.id, e.time_limit_s)
  ::
  (match e.kind with
  | Branch b -> List.concat_map limits (b.then_ @ b.else_)
  | _ -> [])

let plan_limits (plan : Plan.t) = List.concat_map limits plan.checkpoint.events

let write ctx events =
  let dir = bracket_tmpdir ctx in
  let path = Filename.concat dir (id ^ ".plan.json") in
  Out_channel.with_open_text path (fun oc ->
      Printf.fprintf oc
        {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
           "checkpoint": {"id": "%s", "title": "A hunt", "events": [%s]},
           "execution": {"menu": "full"}}|}
        id events);
  (dir, path)

let options pairs =
  List.fold_left (fun o (k, v) -> Run_options.set o k v) Run_options.none pairs

let in_series ?(run = []) ctx events =
  let plan_dir, _ = write ctx events in
  Result.map plan_limits
    (Plan_dir.load_plan ~options:(options run) ~plan_dir id)

let hunt ?(limit = "") action args =
  Printf.sprintf
    {|{"id": "hunt", %s "kind": "game_action", "action": "%s", "args": {%s}}|}
    limit action args

let gift = {|"species": "porygon", "advances": [900, 4000]|}
let wild = {|"species": "tentacool", "location": "route_19"|}
let own_limit = {|"time_limit_s": 1234,|}

let printer = function
  | Error e -> "Error " ^ e
  | Ok l ->
      String.concat "; "
        (List.map
           (fun (id, s) ->
             id ^ " " ^ Option.fold ~none:"none" ~some:string_of_int s)
           l)

let limited name ?run events want =
  name >:: fun ctx ->
  assert_that (in_series ?run ctx events) (equal_to ~printer (Ok want))

let hunt_gets name ?run ?limit action args want =
  limited name ?run (hunt ?limit action args) [ ("hunt", want) ]

let kinds =
  [
    hunt_gets "gift" "gift_rng" gift (Some 2925);
    hunt_gets "surf" "wild_rng" (wild ^ {|, "method": "surf"|}) (Some 5900);
    hunt_gets "fishing" "wild_rng"
      (wild ^ {|, "method": "super_rod"|})
      (Some 8700);
    hunt_gets "Safari Zone" "wild_rng"
      {|"species": "chansey", "location": "safari_zone_area_1_east"|}
      (Some 6650);
    hunt_gets "static" "static_rng" {|"species": "zapdos"|} (Some 7350);
    hunt_gets "roaming, by the run's target"
      ~run:[ ("target", "raikou") ]
      "static_rng" {|"species": "zapdos", "species_option": "target"|}
      (Some 18900);
    hunt_gets "egg held" "egg_rng" {|"phase": "held"|} (Some 20700);
    hunt_gets "egg pickup" "egg_rng" {|"phase": "pickup"|} (Some 29500);
    hunt_gets "egg hatch, no hunt" "egg_rng" {|"phase": "hatch"|} None;
    hunt_gets "another action" "party_swap"
      {|"species": "parasect", "target_slot": 1|} None;
  ]

let tries =
  [
    hunt_gets "the plan's tries" "gift_rng"
      (gift ^ {|, "attempts": 40|})
      (Some 4500);
    hunt_gets "the run's tries over the plan's"
      ~run:[ ("attempts", "10") ]
      "gift_rng"
      (gift ^ {|, "attempts": 40|})
      (Some 1350);
    hunt_gets "the plan's own limit stays" ~limit:own_limit "gift_rng"
      (gift ^ {|, "attempts": 40|})
      (Some 1234);
  ]

let in_branches =
  limited "both arms of a branch"
    (Printf.sprintf
       {|{"id": "choice", "kind": "branch", "when": "option:rng=true",
          "then": [%s], "else": [%s]}|}
       (hunt "gift_rng" gift)
       {|{"id": "other", "kind": "game_action", "action": "wild_rng",
          "args": {"species": "tentacool", "location": "route_19"}}|})
    [ ("choice", None); ("hunt", Some 2925); ("other", Some 5900) ]

let both_paths =
  "a plan file run alone gets the series' limits" >:: fun ctx ->
  let plan_dir, path = write ctx (hunt "gift_rng" gift) in
  let series = Result.map plan_limits (Plan_dir.load_plan ~plan_dir id) in
  let alone = Result.map plan_limits (Plan_command.load_plan path) in
  assert_that alone (equal_to ~printer (Ok [ ("hunt", Some 2925) ]));
  assert_that alone (equal_to ~printer series)

(* The hunts of the repo's plans, at the tries they have without options. *)
let own_plans =
  let hunt program id event want =
    program ^ "'s " ^ id >:: fun _ ->
    let plan_dir =
      Printf.sprintf "src/games/pokemon/frlg/programs/%s/plans" program
      |> Repo_io.Repo_files.require |> Result.get_ok
    in
    let limit =
      Plan_dir.load_plan ~plan_dir id
      |> Result.map (fun p ->
             List.filter (fun (e, _) -> e = event) (plan_limits p))
    in
    assert_that limit (equal_to ~printer (Ok [ (event, Some want) ]))
  in
  [
    hunt "roaming_rng" "01-roaming-rng" "roaming_rng" 18900;
    hunt "egg_rng" "02-egg-held" "egg_held" 20700;
    hunt "egg_rng" "03-egg-pickup" "egg_pickup" 29500;
  ]

module Int_order = struct
  type t = int

  let compare = Int.compare
  let show = string_of_int
end

(* Held phases as slow as the console has been, by their resets: one that
   hatches a test egg takes some twenty times one that finds no egg. *)
let held_covers =
  let covers what ~resets seconds =
    Printf.sprintf "egg held: %d resets, %s" resets what >:: fun _ ->
    assert_that
      (Frlg_actions.Hunt_defaults.time_limit_s Egg_held ~tries:resets)
      (gt (module Int_order) seconds)
  in
  [
    covers "the longest that hatched" ~resets:1 1887;
    covers "five hatched, not yet done" ~resets:11 6895;
    covers "five hatched, cut by a limit" ~resets:15 7201;
    covers "four hatched, not yet done" ~resets:20 5150;
    covers "four hatched, out of resets" ~resets:30 6417;
  ]

let () =
  run_test_tt_main
    ("hunt_time_limits"
    >::: kinds @ tries @ [ in_branches; both_paths ] @ own_plans @ held_covers)
