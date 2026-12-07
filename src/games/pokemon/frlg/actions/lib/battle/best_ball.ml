open Frlg_readers
module M = Menu_input

let name = "best-ball"

let order =
  [
    "master-ball";
    "ultra-ball";
    "great-ball";
    "poke-ball";
    "luxury-ball";
    "premier-ball";
  ]

let pick names =
  List.find_opt
    (fun slug -> Option.is_some (Bag_items.display_name names slug))
    order

let for_policy (p : Pokemon_catch.Catch_state.policy) =
  { p with first_ball_on_other_status = Some name }

let throw_selected slug =
  Bag_items.to_top ();
  Bag_items.select slug;
  Capture_steps.confirm_ball_throw ()

let throw_on_console ~log () =
  let thrown = ref false in
  let attempt () =
    Capture_steps.open_balls_pocket ();
    match pick (Bag_items.list_open_pocket Poke_balls) with
    | Some slug ->
        log ("FRLG catch: Bag -> throw best ball (" ^ slug ^ ")");
        throw_selected slug;
        thrown := true
    | None ->
        log "FRLG catch: no ranked ball read in Poké Balls pocket";
        M.close "the bag" Bag_screen.bag_open
  in
  match M.run attempt with
  | Ok () -> !thrown
  | Error cause ->
      log
        ("FRLG catch: best ball throw failed: "
        ^ Pokemon_engine.Failure.cause_to_string cause);
      ignore (M.run (fun () -> M.close "the bag" Bag_screen.bag_open));
      false
