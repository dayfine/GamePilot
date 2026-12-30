(* Every plan in the repo as Plan_text prints it, for the golden test
   (plans.golden): the program plans under the directory given (the build
   tree's copy of src/games/pokemon/frlg/programs) and PokemonSimulation's authored
   FireRed plans, each loaded as FireRed loads it (Frlg_checkpoints.Plan_file).
   A change that keeps plans.golden as it is reads every plan the same way. *)

let plan_files dir =
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun name -> Filename.check_suffix name ".plan.json")
  |> List.sort compare

(* src/games/pokemon/frlg/programs/**/plans/*.plan.json, named by the
   path under programs/ ("dex/collection/plans/<file>") with "/" on every OS, so the golden file is the
   same on Windows. *)
let rec program_plans ?(under = "") dir =
  Sys.readdir dir |> Array.to_list |> List.sort compare
  |> List.concat_map (fun name ->
         let path = Filename.concat dir name and under = under ^ name ^ "/" in
         if not (Sys.is_directory path) then []
         else if name = "plans" then
           List.map
             (fun file -> (under ^ file, Filename.concat path file))
             (plan_files path)
         else program_plans ~under path)

let authored_plans () =
  let relative = "third_party/PokemonSimulation/data/story/frlg-authored" in
  match Repo_io.Repo_files.locate relative with
  | None -> failwith (relative ^ " not found above the test dir")
  | Some dir ->
      List.map
        (fun name -> ("frlg-authored/" ^ name, Filename.concat dir name))
        (plan_files dir)

let plan_lines (plan : Pokemon_engine.Plan.t) =
  List.concat
    [
      [ Pokemon_engine.Plan_text.outline plan ];
      List.map Pokemon_engine.Plan_text.event plan.checkpoint.events;
      [ Printf.sprintf "retries %d" plan.retries; "postconditions:" ];
      [
        Pokemon_engine.Plan_text.postconditions plan;
        Pokemon_engine.Plan_text.repeat plan;
      ];
    ]

let print (name, path) =
  print_endline ("== " ^ name);
  match Frlg_checkpoints.Plan_file.load path with
  | Ok plan -> List.iter print_endline (plan_lines plan)
  | Error message -> print_endline ("error: " ^ message)

let () =
  List.iter print (program_plans Sys.argv.(1));
  List.iter print (authored_plans ())
