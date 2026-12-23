module Q = Queue_format
module S = Queue_state

type state = Running | Finished | Stopped of string | Not_running
type entry_state = Done | Running_now | Waiting | Out_of_tries | Stopped_here
type follow_up = { step : Q.step; state : entry_state }

type entry = {
  id : string;
  title : string;
  step : Q.step;
  state : entry_state;
  tries : int;
  budget : int;
  follow_ups : follow_up list;
}

type t = {
  run_id : string;
  queue_id : string;
  title : string;
  state : state;
  entries : entry list;
  saved_s : float;
  console : string option;
  series_id : string option;
  run_folder : string option;
  inner_run_id : string option;
}

type process = { pid : int; age_s : int }

let minute_s = 60
let hour_s = 3600
let day_s = 86400

(* [[dd-]hh:]mm:ss *)
let seconds_of_etime text =
  let days, clock =
    match String.split_on_char '-' text with
    | [ d; clock ] -> (int_of_string_opt d, clock)
    | _ -> (Some 0, text)
  in
  let parts = List.map int_of_string_opt (String.split_on_char ':' clock) in
  match (days, parts) with
  | Some d, [ Some m; Some s ] -> Some ((d * day_s) + (m * minute_s) + s)
  | Some d, [ Some h; Some m; Some s ] ->
      Some ((d * day_s) + (h * hour_s) + (m * minute_s) + s)
  | _ -> None

let process_of_ps_line line =
  match
    String.split_on_char ' ' (String.trim line) |> List.filter (( <> ) "")
  with
  | [ pid; stat; etime ] when not (String.starts_with ~prefix:"Z" stat) -> (
      match (int_of_string_opt pid, seconds_of_etime etime) with
      | Some pid, Some age_s -> Some { pid; age_s }
      | _ -> None)
  | _ -> None

(* ps counts whole seconds. *)
let clock_slack_s = 2.

let wrote p ~now_s ~saved_s =
  now_s -. float_of_int p.age_s <= saved_s +. clock_slack_s

let state_of ~alive q (st : S.t) =
  match (S.next q st, st.stopped) with
  | S.Finished, _ -> Finished
  | _, Some why -> Stopped why
  | _, None -> if alive then Running else Not_running

(* What the queue's next action is doing now. *)
let current_state = function
  | Running -> Running_now
  | Stopped _ -> Stopped_here
  | Finished | Not_running -> Waiting

let is_current action (e : Q.entry) =
  match action with
  | S.Try c | S.Follow_up (c, _) -> c.Q.id = e.id
  | S.Finished -> false

let entry_state ~current action e = function
  | S.Passed -> Done
  | S.Spent -> Out_of_tries
  | S.Pending | S.Following _ ->
      if is_current action e then current else Waiting

let follow_up_state ~entry_state status i =
  match status with
  | S.Passed -> Done
  | S.Following n when i < n -> Done
  | S.Following n when i = n -> entry_state
  | S.Following _ | S.Pending | S.Spent -> Waiting

let entry ~current action (st : S.t) ~rounds (e : Q.entry) =
  let saved =
    List.find_opt (fun (s : S.entry_state) -> s.id = e.id) st.entries
  in
  let status, tries =
    Option.fold ~none:(S.Pending, 0)
      ~some:(fun (s : S.entry_state) -> (s.status, s.tries))
      saved
  in
  let entry_state = entry_state ~current action e status in
  let follow_up i step =
    { step; state = follow_up_state ~entry_state status i }
  in
  {
    id = e.id;
    title = Option.value e.title ~default:e.id;
    step = e.step;
    state = entry_state;
    tries;
    budget = e.attempts * rounds;
    follow_ups = List.mapi follow_up e.on_pass;
  }

let entries ~current (q : Q.t) st =
  let entry = entry ~current (S.next q st) st in
  let group (g : Q.group) = List.map (entry ~rounds:g.rounds) g.entries in
  List.concat_map group q.groups

let live_entries = entries ~current:Running_now

let make ~run_id ~saved_s ~alive (q : Q.t) (st : S.t) =
  let state = state_of ~alive q st in
  {
    run_id;
    queue_id = q.id;
    title = q.title;
    state;
    entries = entries ~current:(current_state state) q st;
    saved_s;
    console = None;
    series_id = None;
    run_folder = None;
    inner_run_id = None;
  }

let current_step t =
  List.find_opt (fun (e : entry) -> e.state = Running_now) t.entries
  |> Option.map (fun (e : entry) -> (e.step.target, e.step.checkpoint))

let on_another_console a b =
  match (a.console, b.console) with Some a, Some b -> a <> b | _ -> false

let with_inner_run all t =
  let runs_the_same other =
    other.run_id <> t.run_id && other.state = Running
    && current_step other = current_step t
    && not (on_another_console other t)
  in
  if t.state <> Running || t.series_id <> None then t
  else
    match List.filter runs_the_same all with
    | [ inner ] when inner.series_id <> None ->
        {
          t with
          series_id = inner.series_id;
          run_folder = inner.run_folder;
          inner_run_id = Some inner.run_id;
          console = (match t.console with None -> inner.console | own -> own);
        }
    | _ -> t

let rank t =
  match (t.state, t.inner_run_id) with
  | Running, Some _ -> 0
  | Running, None -> 1
  | _ -> 2

let in_order ts =
  let compare a b =
    match Int.compare (rank a) (rank b) with
    | 0 -> Float.compare b.saved_s a.saved_s
    | c -> c
  in
  List.stable_sort compare ts
