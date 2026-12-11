let console_save (setup : Live_checkpoint.setup) =
  match (setup.backend, setup.console_id) with
  | Daemon_process.Switch _, Some id -> Some (Census_cache.Console id)
  | _ -> None

let report ~log what = function
  | Ok () -> ()
  | Error e -> log (Printf.sprintf "[Party] cache not %s: %s" what e)

let fresh ~log save =
  match Party_cache.fresh save with
  | Ok kept -> kept
  | Error e ->
      log ("[Party] cache not read: " ^ e);
      None

let kept_look ~log save =
  match Party_look.load save with
  | Ok kept -> kept
  | Error e ->
      log ("[Party] kept look not read: " ^ e);
      None

(* The look and members of a full read, kept when every member read whole;
   else the kept look dropped, as it stands for another party. *)
let keep_look ~log ~run save look members =
  let party = Party_cache.of_read ~run members in
  match look with
  | Some look when List.length party.members = List.length members ->
      report ~log "kept" (Party_look.store save { look; party })
  | _ -> report ~log "dropped" (Party_look.drop save)

let log_kept_members ~log (kept : Party_cache.t) =
  List.iter
    (fun (m : Room_policy.member) ->
      log
        (Printf.sprintf "Party: slot %d is %s (kept)." m.slot
           (Room_policy.member_to_string m)))
    kept.members

let taken_from_look ~log (kept : Party_look.t) =
  log
    (Printf.sprintf
       "[Party] the party menu looks as at run %s's full read: its %d members \
        taken from it."
       kept.party.run
       (List.length kept.party.members));
  log_kept_members ~log kept.party;
  Some kept.party.members

(* Every member read, unless [by_look] and the party menu looks as at the save's
   last full read. *)
let full ~log ~run ~by_look save why =
  log ("[Party] reading every member: " ^ why);
  let kept = if by_look then kept_look ~log save else None in
  let module R = Frlg_checkpoints.Postcondition_reads in
  match
    ( R.party_unless_unchanged ~log
        ~kept:(Option.map (fun (k : Party_look.t) -> k.look) kept),
      kept )
  with
  | Some (Unchanged _), Some kept -> taken_from_look ~log kept
  | Some (Read { look; members }), _ ->
      keep_look ~log ~run save look members;
      Some members
  | (None | Some (Unchanged _)), _ -> None

let log_kept ~log (kept : Party_cache.t) =
  log ("Party: " ^ Party_cache.describe kept ^ ".");
  log_kept_members ~log kept

let with_kept ~log ~run save (kept : Party_cache.t) =
  let full = full ~log ~run ~by_look:true save in
  let known = List.length kept.members in
  match Frlg_checkpoints.Postcondition_reads.party_after ~log ~known with
  | None -> full "the party menu's count did not read"
  | Some (count, later) -> (
      match Party_cache.use kept ~count with
      | All_kept members ->
          log_kept ~log kept;
          Some members
      | Read_after members ->
          log_kept ~log kept;
          Some (members @ later)
      | Read_all why -> full why)

let from_save ~log ~run save =
  match fresh ~log save with
  | Some kept -> with_kept ~log ~run save kept
  | None ->
      full ~log ~run ~by_look:true save
        "no kept party for this save since its last pass"

let keep ~log ~run save members =
  report ~log "kept" (Party_cache.store save (Party_cache.of_read ~run members))

let read ~log ~run ~use_kept = function
  | None -> Frlg_checkpoints.Postcondition_reads.party_summary ~log
  | Some save ->
      let members =
        if use_kept then from_save ~log ~run save
        else full ~log ~run ~by_look:false save "--full-party-read"
      in
      Option.iter (keep ~log ~run save) members;
      members

let drop_look (cp : Live_checkpoint.checkpoint) save =
  print_endline
    ("[Party] kept look dropped: " ^ cp.id
   ^ " may change moves the party menu does not show.");
  report ~log:print_endline "dropped" (Party_look.drop save)

let before_run (setup : Live_checkpoint.setup) (cp : Live_checkpoint.checkpoint)
    =
  let shows =
    Frlg_checkpoints.Party_effects.move_changes_show
      ~options:setup.program_options cp.plan
  in
  if not shows then Option.iter (drop_look cp) (console_save setup)

let held setup = Option.bind (console_save setup) (fresh ~log:print_endline)

let at_start setup (cp : Live_checkpoint.checkpoint) =
  match (cp.partial, cp.plan.repeat, held setup) with
  | None, None, Some kept -> kept.members
  | _ -> []

let forget setup =
  Option.iter
    (fun save -> report ~log:print_endline "dropped" (Party_cache.drop save))
    (console_save setup)

let after_pass (setup : Live_checkpoint.setup) (cp : Live_checkpoint.checkpoint)
    records held =
  let carry (kept : Party_cache.t) (record : Run_record.t) =
    Party_cache.after_pass ~options:setup.program_options cp.plan
      ~run:(Filename.basename record.dir)
      kept
  in
  match (console_save setup, held, records) with
  | Some save, Some kept, _ :: _
    when setup.save_after_pass && Live_checkpoint.partial_range cp = None ->
      let kept = List.fold_left carry kept records in
      print_endline ("[Party] kept after the pass: " ^ Party_cache.describe kept);
      report ~log:print_endline "kept" (Party_cache.store save kept)
  | _ -> forget setup
