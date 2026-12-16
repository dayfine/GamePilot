module Scope = Scope
module Coord_log = Coord_log
module Barrier = Barrier
module Ivar = Ivar
module Mailbox = Mailbox

type policy = Fail_fast | Wait_all
type 'a slot_result = { slot : string; outcome : ('a, string) result }

let cancel_on_failure ~policy ~phase_scope ~slot msg =
  match policy with
  | Wait_all -> ()
  | Fail_fast ->
      let reason = Printf.sprintf "slot %s failed: %s" slot msg in
      Scope.cancel phase_scope ~target_slot:slot ~reason

let run_slot ~policy ~phase_scope ~results ~index ~slot worker () =
  let completed = ref false in
  Fun.protect
    ~finally:(fun () ->
      if not !completed then (
        let msg = Printf.sprintf "slot %s terminated unexpectedly" slot in
        results.(index) <- Some (Error msg);
        cancel_on_failure ~policy ~phase_scope ~slot msg))
    (fun () ->
      let outcome = worker ~scope:phase_scope ~slot in
      completed := true;
      results.(index) <- Some outcome;
      match outcome with
      | Ok _ -> ()
      | Error msg -> cancel_on_failure ~policy ~phase_scope ~slot msg)

let collect_slot results index slot =
  let outcome =
    match results.(index) with
    | Some r -> r
    | None -> Error (Printf.sprintf "slot %s produced no result" slot)
  in
  { slot; outcome }

let spawn_and_join ~policy ~phase_scope ~slots worker =
  let results = Array.make (List.length slots) None in
  let spawn index slot =
    Thread.create
      (run_slot ~policy ~phase_scope ~results ~index ~slot worker)
      ()
  in
  let threads = List.mapi spawn slots in
  List.iter Thread.join threads;
  List.mapi (collect_slot results) slots

let run_parallel ?parent ?log ~policy ~slots worker =
  match slots with
  | [] -> []
  | _ ->
      let phase_scope = Scope.create ?parent ?log ~id:"run_parallel" () in
      Fun.protect
        ~finally:(fun () -> Scope.detach phase_scope)
        (fun () -> spawn_and_join ~policy ~phase_scope ~slots worker)

let all_ok slot_results =
  let oks, errs =
    List.fold_left
      (fun (oks, errs) { slot; outcome } ->
        match outcome with
        | Ok v -> ((slot, v) :: oks, errs)
        | Error msg -> (oks, Printf.sprintf "%s: %s" slot msg :: errs))
      ([], []) slot_results
  in
  match List.rev errs with
  | [] -> Ok (List.rev oks)
  | failures -> Error (String.concat "; " failures)
