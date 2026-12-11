module R = Program_registry
module Cs = Program_registry.Console_state
module E = Sequence_expand

let ( let* ) = Result.bind

type checked_step = {
  step : E.expanded_step;
  program : R.t;
  checked_options : Run_options.t;
  states : Cs.endpoints;
}

let build_checked ~prefix (s : E.expanded_step) (program : R.t) =
  match R.check_options (Some program) s.options with
  | Error e -> Error (prefix ^ e)
  | Ok checked_options ->
      let states =
        program.console_states ~first_checkpoint:None checked_options
      in
      Ok { step = s; program; checked_options; states }

let check_step ~backend (s : E.expanded_step) =
  let prefix = Printf.sprintf "step %d (%s): " s.index s.program in
  match R.find s.program with
  | None -> Error (prefix ^ "unknown program")
  | Some program when not (List.mem backend program.backends) ->
      Error (prefix ^ "does not run on backend " ^ R.backend_name backend)
  | Some program -> build_checked ~prefix s program

let check_handoff (prev : checked_step) (next : checked_step) =
  match Cs.mismatch ~after:prev.states.leaves ~before:next.states.starts_on with
  | None -> Ok ()
  | Some why ->
      Error
        (Printf.sprintf "step %d (%s) -> step %d (%s): %s" prev.step.index
           prev.program.id next.step.index next.program.id why)

let rec check_pairs = function
  | [] | [ _ ] -> Ok ()
  | a :: (b :: _ as rest) ->
      let* () = check_handoff a b in
      check_pairs rest

let check_wrap_around = function
  | [] -> Ok ()
  | first :: _ as all ->
      let last = List.nth all (List.length all - 1) in
      check_handoff last first

let check ?(backend = R.Switch) ?(check_wrap = false) (exp : E.expanded) =
  let* checked =
    List.fold_left
      (fun acc s ->
        let* acc = acc in
        let* c = check_step ~backend s in
        Ok (c :: acc))
      (Ok []) exp.steps
    |> Result.map List.rev
  in
  let* () = check_pairs checked in
  let* () = if check_wrap then check_wrap_around checked else Ok () in
  Ok checked
