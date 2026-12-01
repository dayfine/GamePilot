open Checkpoint_state

let regrowing t run =
  let before = map_now t in
  let outcome = run () in
  let after = map_now t in
  t.world <- Tree_cut.regrown t.world ~before ~after;
  if after <> before then
    t.world <- Frlg_overworld.Frlg_steps.boulders_back t.world;
  outcome

(* The fork's tree_cut, after its cut_tree event passed. Its direction, which
   the event's decoder read, should be there; when it is missing or bad the
   event fails as [bad_args] rather than leave the tree standing unnoticed. *)
let tree_cut t at args =
  Grid_maps.Grid_field.direction ~where:"cut_tree: " "direction" args
  |> Result.map_error (Pokemon_engine.Failure.cause ~repeats:true "bad_args")
  |> Result.map (fun direction ->
         let world, on_tree = Tree_cut.cut t.world at direction in
         t.world <- world;
         t.at <- Some on_tree)

let cutting t (name, (handler : Pokemon_engine.Game.game_action)) =
  let cut event args =
    let before = t.at in
    let outcome = handler event args in
    match (outcome, before) with
    | Ok (), Some at -> tree_cut t at args
    | _ -> outcome
  in
  if name = "cut_tree" then (name, cut) else (name, handler)
