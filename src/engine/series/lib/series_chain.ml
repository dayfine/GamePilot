open Engine_run

type 'a item = { value : 'a; next : 'a option; continuing_from_pass : bool }
type trial = { number : int; continuing_from_pass : bool; passes_so_far : int }

let already_at_start ~continuing_from_pass ~trial ~attempt =
  continuing_from_pass && trial = 1 && attempt = 1

let trial_already_at_start t ~attempt =
  already_at_start ~continuing_from_pass:t.continuing_from_pass ~trial:t.number
    ~attempt

let needs_reload t ~attempt = t.number > 1 || attempt > 1

let should_save_end ~(policy : Checkpoint_trials.policy) ~save_after_pass t =
  save_after_pass && t.number = policy.runs
  && t.passes_so_far + 1 >= policy.passes_needed

let run_chain ?after items f =
  let rec go ~continuing_from_pass = function
    | [] -> true
    | value :: rest ->
        let next = match rest with n :: _ -> Some n | [] -> after in
        if f { value; next; continuing_from_pass } then
          go ~continuing_from_pass:true rest
        else false
  in
  go ~continuing_from_pass:false items

let run_trials policy ~continuing_from_pass ~trial run =
  let passes = ref 0 in
  Checkpoint_trials.until_decided policy ~trial (fun number ->
      let res = run { number; continuing_from_pass; passes_so_far = !passes } in
      (match res with
      | Ok r when trial r = Checkpoint_trials.Passed -> incr passes
      | Ok _ | Error _ -> ());
      res)

let run_attempts ~retries ~attempt_of run =
  let rec loop attempt prev =
    let result = run attempt in
    let tried = prev @ [ attempt_of result ] in
    match Checkpoint_trials.attempts ~retries tried with
    | Checkpoint_trials.Attempt_again -> loop (attempt + 1) tried
    | verdict -> (verdict, result)
  in
  loop 1 []

let verdict_outcome ?(note = "") ~id = function
  | Checkpoint_trials.Checkpoint_passed { passes; runs } ->
      let line =
        Printf.sprintf "[Checkpoints] %s: passed (%d of %d runs)%s" id passes
          runs note
      in
      (true, Some line)
  | Checkpoint_trials.Stopped why ->
      (false, Some (Printf.sprintf "[Checkpoints] %s: stopped: %s" id why))
  | Checkpoint_trials.Run_again -> (false, None)
