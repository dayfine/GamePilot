(* The fly_slot run option (Frlg_actions.Fly_args) is declared by exactly the
   FRLG programs whose plans fly, on the repo's own plans (found with
   Repo_io.Repo_files, as gamepilot run finds them): a Fly with no slot fails
   at once, so a program that flies must take it. *)

open OUnit2
open Matchers

(* A roaming legendary's static_rng flies to Pallet Town inside the action
   (Frlg_actions.Roamer_search), no plan event of its own. *)
let finds_roamer (e : Pokemon_engine.Plan.event) =
  match (e.kind, e.way) with
  | Named_action args, Some "static_rng" -> (
      match List.assoc_opt "species" args with
      | Some (`String s) -> List.mem s Frlg_actions.Static_targets.roamer_ids
      | _ -> false)
  | _ -> false

(* Whether any checkpoint in the plan folder flies. *)
let flies dir =
  let flies_in id =
    let plan =
      Result.get_ok (Frlg_series.Plan_dir.load_plan ~plan_dir:dir id)
    in
    List.exists
      (fun (e : Pokemon_engine.Plan.event) ->
        e.way = Some "fly" || finds_roamer e)
      plan.checkpoint.events
  in
  List.exists flies_in (Result.get_ok (Frlg_series.Plan_dir.checkpoint_ids dir))

let declares_fly_slot (p : Program_registry.t) =
  List.exists
    (fun (o : Run_options.declared) -> o.key = Frlg_actions.Fly_args.option_key)
    p.options

(* The FRLG programs whose plans fly without the option, or that take it and
   never fly. *)
let mismatches () =
  List.filter_map
    (fun (p : Program_registry.t) ->
      match Option.bind p.checkpoints Repo_io.Repo_files.locate with
      | Some dir
        when p.game.game_id = "frlg" && declares_fly_slot p <> flies dir ->
          Some p.id
      | _ -> None)
    Program_registry.all

let () =
  run_test_tt_main
    ("fly_slot_option"
    >::: [
           ( "declared by exactly the FRLG programs whose plans fly" >:: fun _ ->
             assert_that (mismatches ())
               (equal_to ~printer:(String.concat ", ") []) );
         ])
