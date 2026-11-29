open Checkpoint_state

let regrowing t run =
  let before = map_now t in
  let outcome = run () in
  t.world <- Tree_cut.regrown t.world ~before ~after:(map_now t);
  outcome

(* The fork's tree_cut, after its cut_tree event passed (so its direction,
   which the event's decoder read, is there). *)
let tree_cut t at args =
  match Grid_maps.Grid_field.direction ~where:"cut_tree: " "direction" args with
  | Ok direction ->
      let world, on_tree = Tree_cut.cut t.world at direction in
      t.world <- world;
      t.at <- Some on_tree
  | Error _ -> ()

let cutting t (name, (handler : Pokemon_engine.Game.game_action)) =
  let cut event args =
    let before = t.at in
    let outcome = handler event args in
    (match (outcome, before) with
    | Ok (), Some at -> tree_cut t at args
    | _ -> ());
    outcome
  in
  if name = "cut_tree" then (name, cut) else (name, handler)
