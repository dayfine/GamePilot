module D = Frlg_checkpoints.Box_deposits
module B = Living_dex_borrowed
module E = Frlg_actions.Box_census_steps
module L = Frlg_actions.Census_ledger
module T = Frlg_actions.Deposit_target

let ( let* ) = Result.bind
let say line = print_endline ("[Census] " ^ line)
let in_box (e : E.entry) = e.box >= 0

(* Each item applied in order; the first error stops. *)
let fold_ok f acc items =
  List.fold_left (fun acc x -> Result.bind acc (fun a -> f a x)) (Ok acc) items

(* The first party row of this species leaves: the Day Care took it. *)
let leave_party species entries =
  let rec go = function
    | [] -> []
    | (e : E.entry) :: rest when e.box < 0 && e.species = Some species -> rest
    | e :: rest -> e :: go rest
  in
  go entries

let in_party species (e : E.entry) = e.box < 0 && e.species = Some species

(* The party rows numbered again from 0, in order. *)
let renumber entries =
  let boxes, party = List.partition in_box entries in
  boxes
  @ List.mapi (fun i (e : E.entry) -> { e with slot = i; position = i }) party

let party_row species shiny : E.entry =
  {
    box = -1;
    walked = -1;
    slot = 0;
    position = 0;
    species = Some species;
    level = None;
    shiny;
  }

let deposited (d : D.deposit) ~shiny (slot : Frlg_actions.Living_dex_plan.slot)
    : E.entry =
  {
    box = slot.box;
    walked = slot.box - 1;
    slot = slot.pos;
    position = slot.pos;
    species = Some d.species;
    level = None;
    shiny;
  }

(* The last party row of this species, which the PC's DEPOSIT takes
   ({!Frlg_actions.Party_to_box}), and the entries without it. *)
let take_last species entries =
  let rec go after = function
    | [] -> Error (species ^ ": not in the kept census's party")
    | e :: before when in_party species e -> Ok (e, List.rev_append before after)
    | e :: before -> go (e :: after) before
  in
  go [] (List.rev entries)

let elsewhere (slot : Frlg_actions.Living_dex_plan.slot) (e : E.entry) =
  not (e.box = slot.box && e.position = slot.pos)

(* The entries once the member stored left the party, and its shininess: a
   catch has no party row, any other is shiny as its row says. *)
let stored (d : D.deposit) entries =
  if d.caught then Ok (entries, d.shiny)
  else
    let* row, others = take_last d.species entries in
    Ok (renumber others, row.shiny)

let deposit names (entries, borrowed) (d : D.deposit) =
  match T.choice names d.species d.target with
  | Error cause -> Error (d.species ^ ": " ^ cause.detail)
  | Ok { slot; _ } ->
      let* others, shiny = stored d (List.filter (elsewhere slot) entries) in
      Ok (others @ [ deposited d ~shiny slot ], borrowed)

(* The first party member of the species goes to the Day Care: a shiny one is
   borrowed there. *)
let leave (entries, borrowed) species =
  match List.find_opt (in_party species) entries with
  | None -> Error (species ^ ": not in the kept census's party")
  | Some e ->
      let borrowed =
        if e.shiny = Some true then B.borrow species B.Daycare borrowed
        else borrowed
      in
      Ok (renumber (leave_party species entries), borrowed)

(* The member comes back to the end of the party: a shiny borrowed at the Day
   Care is borrowed in the party now, still out of its slot. *)
let take (entries, borrowed) species =
  let shiny = List.assoc_opt species borrowed = Some B.Daycare in
  let borrowed =
    if shiny then B.borrow species B.Party borrowed else borrowed
  in
  let row = party_row species (if shiny then Some true else None) in
  (renumber (entries @ [ row ]), borrowed)

(* The named slot, which must hold the species. *)
let named_entry entries species (slot : Frlg_actions.Living_dex_plan.slot) =
  let at (e : E.entry) =
    in_box e && (e.box, e.position) = (slot.box, slot.pos)
  in
  let where = Printf.sprintf "%s: Box %d pos %d" species slot.box slot.pos in
  match List.find_opt at entries with
  | Some e when e.species = Some species -> Ok e
  | Some _ -> Error (where ^ " holds another species")
  | None -> Error (where ^ " is empty in the kept census")

(* The one box slot of the census holding the species. *)
let only_entry entries species =
  let held = List.filter (fun e -> in_box e && e.species = Some species) in
  let unread = List.exists (fun e -> in_box e && e.species = None) entries in
  match held entries with
  | [ e ] when not unread -> Ok e
  | [ _ ] -> Error (species ^ ": a box slot's species was not read")
  | [] -> Error (species ^ ": no box slot of the kept census holds one")
  | _ -> Error (species ^ ": more than one box slot holds one")

(* The box slot the withdrawal took goes to the end of the party: a shiny
   one is borrowed there. *)
let withdraw (entries, borrowed) (w : D.withdrawal) =
  let* e =
    match w.from with
    | Some slot -> named_entry entries w.species slot
    | None -> only_entry entries w.species
  in
  let borrowed =
    if e.shiny = Some true then B.borrow w.species B.Party borrowed
    else borrowed
  in
  let others = List.filter (fun o -> o != e) entries in
  Ok (renumber (others @ [ party_row w.species e.shiny ]), borrowed)

let leave_all acc species = fold_ok leave acc species

(* The party rows' indexes [a] and [b] (from 0) traded. *)
let swap_rows entries a b =
  let boxes, party = List.partition in_box entries in
  let n = List.length party in
  if a < 0 || b < 0 || a >= n || b >= n then
    Error
      (Printf.sprintf "a swap of slots %d and %d in a party of %d" (a + 1)
         (b + 1) n)
  else
    let at i = List.nth party i in
    let pick i _ = if i = a then at b else if i = b then at a else at i in
    Ok (renumber (boxes @ List.mapi pick party))

let index_of species entries =
  let party = List.filter (fun (e : E.entry) -> e.box < 0) entries in
  let rec go i = function
    | [] -> Error (species ^ ": not in the kept census's party")
    | (e : E.entry) :: _ when e.species = Some species -> Ok i
    | _ :: rest -> go (i + 1) rest
  in
  go 0 party

let swap (entries, borrowed) = function
  | `Slots (a, b) ->
      Result.map (fun es -> (es, borrowed)) (swap_rows entries (a - 1) (b - 1))
  | `Species (species, slot) ->
      let* i = index_of species entries in
      let* es = swap_rows entries i (slot - 1) in
      Ok (es, borrowed)

let apply_move acc (move : Frlg_checkpoints.Party_moves.t) =
  match move with
  | Leaves species -> leave_all acc species
  | Takes species -> Ok (take acc species)
  | Swaps (a, b) -> swap acc (`Slots (a, b))
  | Swaps_to (species, slot) -> swap acc (`Species (species, slot))

let empty box (entries, borrowed) =
  (List.filter (fun (e : E.entry) -> e.box <> box) entries, borrowed)

let apply_change names acc = function
  | D.Withdrawn w -> withdraw acc w
  | D.Deposited d -> deposit names acc d
  | D.Moved m -> apply_move acc m
  | D.Emptied box -> Ok (empty box acc)

let apply names changes acc = fold_ok (apply_change names) acc changes

let keep ?cache_dir save ~from entries =
  let* () = Census_cache.store ?dir:cache_dir save (L.to_census_json entries) in
  Living_dex_file.keep
    ?dir:(Dex_folder.of_census_dir cache_dir)
    save ~from entries

let kept_line changes =
  let count p = List.length (List.filter p changes) in
  let stored = D.(function Deposited d -> Some d.species | _ -> None) in
  let stored = List.filter_map stored changes in
  Printf.sprintf
    "kept census updated with %d withdrawal(s), %d deposit(s), %d party \
     move(s) and %d box(es) emptied%s"
    (count (function D.Withdrawn _ -> true | _ -> false))
    (List.length stored)
    (count (function D.Moved _ -> true | _ -> false))
    (count (function D.Emptied _ -> true | _ -> false))
    (if stored = [] then "" else ": " ^ String.concat ", " stored)

let store_changes ?cache_dir save ~id file changes =
  let* entries = Census_cache.load file in
  let names = Frlg_actions.Text_data.species_names () in
  let dir = Dex_folder.of_census_dir cache_dir in
  let* borrowed = B.load ?dir save in
  let* entries, after = apply names changes (entries, borrowed) in
  let* () = if after = borrowed then Ok () else B.store ?dir save after in
  let* () = keep ?cache_dir save ~from:("pass of " ^ id) entries in
  Ok (kept_line changes)

let whole ~partial =
  if partial then Error "the run covered part of its events" else Ok ()

let known_changes ~partial ~options plan =
  let* () = whole ~partial in
  D.of_plan ~options plan

let update ?cache_dir save ~id ~partial ~options plan =
  let* changes = known_changes ~partial ~options plan in
  let* file =
    Option.to_result ~none:"no kept census since the save's last pass"
      (Census_cache.fresh ?dir:cache_dir save)
  in
  if changes = [] then Ok "no box changed: the kept census stays"
  else store_changes ?cache_dir save ~id file changes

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
      report "census not marked stale"
        (Census_cache.mark_pass ?dir:cache_dir save);
      Living_dex_deposits.after_pass
        ?dir:(Dex_folder.of_census_dir cache_dir)
        save ~id
        (known_changes ~partial ~options plan)

let console_save (setup : Live_checkpoint.setup) =
  match (setup.backend, setup.console_id) with
  | Daemon_process.Switch _, Some id -> Some (Census_cache.Console id)
  | _ -> None

(* A repeating checkpoint's rounds: each pass of the plan keeps every box and
   the party only when its plan is known to move no one. *)
let rounds_keep_boxes ~partial ~options plan =
  let* changes = known_changes ~partial ~options plan in
  if changes = [] then Ok ()
  else
    Error
      "each round changes the boxes or the party, a number of times the plan \
       does not count"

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
