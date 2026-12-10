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

let full ~log why =
  log ("[Party] reading every member: " ^ why);
  Frlg_checkpoints.Postcondition_reads.party_summary ~log

let log_kept ~log (kept : Party_cache.t) =
  log ("Party: " ^ Party_cache.describe kept ^ ".");
  List.iter
    (fun (m : Room_policy.member) ->
      log
        (Printf.sprintf "Party: slot %d is %s (kept)." m.slot
           (Room_policy.member_to_string m)))
    kept.members

let with_kept ~log (kept : Party_cache.t) =
  let known = List.length kept.members in
  match Frlg_checkpoints.Postcondition_reads.party_after ~log ~known with
  | None -> full ~log "the party menu's count did not read"
  | Some (count, later) -> (
      match Party_cache.use kept ~count with
      | All_kept members ->
          log_kept ~log kept;
          Some members
      | Read_after members ->
          log_kept ~log kept;
          Some (members @ later)
      | Read_all why -> full ~log why)

let from_save ~log save =
  match fresh ~log save with
  | Some kept -> with_kept ~log kept
  | None -> full ~log "no kept party for this save since its last pass"

let keep ~log ~run save members =
  report ~log "kept" (Party_cache.store save (Party_cache.of_read ~run members))

let read ~log ~run ~use_kept = function
  | None -> Frlg_checkpoints.Postcondition_reads.party_summary ~log
  | Some save ->
      let members =
        if use_kept then from_save ~log save else full ~log "--full-party-read"
      in
      Option.iter (keep ~log ~run save) members;
      members

let held setup = Option.bind (console_save setup) (fresh ~log:print_endline)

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
