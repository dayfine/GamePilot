module D = Frlg_checkpoints.Box_deposits
module E = Frlg_actions.Box_census_steps
module L = Frlg_actions.Census_ledger

let ( let* ) = Result.bind
let say line = print_endline ("[Census] " ^ line)

(* The first party row of this species leaves: the deposit took it. *)
let leave_party species entries =
  let rec go = function
    | [] -> []
    | (e : E.entry) :: rest when e.box < 0 && e.species = Some species -> rest
    | e :: rest -> e :: go rest
  in
  go entries

let deposited (d : D.deposit) (slot : Frlg_actions.Living_dex_plan.slot) :
    E.entry =
  {
    box = slot.box;
    walked = slot.box - 1;
    slot = slot.pos;
    position = slot.pos;
    species = Some d.species;
    shiny = d.shiny;
  }

let elsewhere (slot : Frlg_actions.Living_dex_plan.slot) (e : E.entry) =
  not (e.box = slot.box && e.position = slot.pos)

let held_at (slot : Frlg_actions.Living_dex_plan.slot) entries =
  not (List.for_all (elsewhere slot) entries)

let place names entries (d : D.deposit) =
  match Frlg_actions.Deposit_target.slot names d.species d.target with
  | Error cause -> Error (d.species ^ ": " ^ cause.detail)
  | Ok slot
    when d.target = Frlg_actions.Deposit_target.Living_dex_if_free
         && held_at slot entries ->
      Error (d.species ^ ": its slot was filled, so the PC chose the box")
  | Ok slot ->
      let others = List.filter (elsewhere slot) entries in
      let others = if d.caught then others else leave_party d.species others in
      Ok (others @ [ deposited d slot ])

let apply_deposits names deposits entries =
  List.fold_left
    (fun acc d ->
      let* entries = acc in
      place names entries d)
    (Ok entries) deposits

let keep ?cache_dir save ~from entries =
  let* () = Census_cache.store ?dir:cache_dir save (L.to_census_json entries) in
  Living_dex_file.keep
    ?dir:(Dex_folder.of_census_dir cache_dir)
    save ~from entries

let names_of deposits =
  String.concat ", " (List.map (fun (d : D.deposit) -> d.species) deposits)

let store_deposits ?cache_dir save ~id file deposits =
  let* entries = Census_cache.load file in
  let names = Frlg_actions.Text_data.species_names () in
  let* entries = apply_deposits names deposits entries in
  let* () = keep ?cache_dir save ~from:("pass of " ^ id) entries in
  Ok
    (Printf.sprintf "kept census updated with %d deposit(s): %s"
       (List.length deposits) (names_of deposits))

let update ?cache_dir save ~id ~partial ~options plan =
  let* () =
    if partial then Error "the run covered part of its events" else Ok ()
  in
  let* deposits = D.of_plan ~options plan in
  let* file =
    Option.to_result ~none:"no kept census since the save's last pass"
      (Census_cache.fresh ?dir:cache_dir save)
  in
  if deposits = [] then Ok "no box changed: the kept census stays"
  else store_deposits ?cache_dir save ~id file deposits

let report what = Result.iter_error (fun e -> say (what ^ ": " ^ e))

let mark_stale ?cache_dir save =
  report "census not marked stale" (Census_cache.mark_pass ?dir:cache_dir save);
  report "living dex not marked stale"
    (Living_dex_file.mark_stale ?dir:(Dex_folder.of_census_dir cache_dir) save)

let after_pass ?cache_dir save ~id ~partial ~options plan =
  match update ?cache_dir save ~id ~partial ~options plan with
  | Ok kept -> say kept
  | Error why ->
      say ("census out of date: " ^ why);
      mark_stale ?cache_dir save

let console_save (setup : Live_checkpoint.setup) =
  match (setup.backend, setup.console_id) with
  | Daemon_process.Switch _, Some id -> Some (Census_cache.Console id)
  | _ -> None

(* A repeating checkpoint's rounds: each pass of the plan keeps every box only
   when its plan is known to change none. *)
let rounds_keep_boxes ~partial ~options plan =
  let* () =
    if partial then Error "the run covered part of its events" else Ok ()
  in
  let* deposits = D.of_plan ~options plan in
  if deposits = [] then Ok ()
  else Error ("each round deposits " ^ names_of deposits)

let after_rounds ?cache_dir save ~partial ~options plan =
  match rounds_keep_boxes ~partial ~options plan with
  | Ok () -> say "the rounds changed no box: the kept census stays"
  | Error why ->
      say ("census out of date: " ^ why);
      mark_stale ?cache_dir save

let of_rounds setup (cp : Live_checkpoint.checkpoint) =
  Option.iter
    (fun save ->
      after_rounds save
        ~partial:(Live_checkpoint.partial_range cp <> None)
        ~options:cp.options cp.plan)
    (console_save setup)

let of_pass setup (cp : Live_checkpoint.checkpoint) =
  Option.iter
    (fun save ->
      after_pass save ~id:cp.id
        ~partial:(Live_checkpoint.partial_range cp <> None)
        ~options:cp.options cp.plan)
    (console_save setup)
