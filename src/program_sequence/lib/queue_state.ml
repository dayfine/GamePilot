module Q = Queue_format
module F = Json_field

let ( let* ) = Result.bind
let ( let+ ) = F.( let+ )

type status = Pending | Following of int | Passed | Spent

type entry_state = {
  id : string;
  status : status;
  rounds_done : int;
  tries_in_round : int;
  tries : int;
}

type t = {
  run_id : string;
  queue_id : string;
  entries : entry_state list;
  stopped : string option;
  pid : int option;
}

type action = Try of Q.entry | Follow_up of Q.entry * int | Finished
type outcome = Pass | Miss | Hard of string | Stop_asked

let fresh (e : Q.entry) =
  {
    id = e.id;
    status = Pending;
    rounds_done = 0;
    tries_in_round = 0;
    tries = 0;
  }

let init ~run_id (q : Q.t) =
  {
    run_id;
    queue_id = q.id;
    entries = List.map fresh (Q.entries q);
    stopped = None;
    pid = None;
  }

let state_of t (e : Q.entry) =
  match List.find_opt (fun s -> s.id = e.id) t.entries with
  | Some s -> s
  | None -> fresh e

let following t q =
  List.find_map
    (fun (e : Q.entry) ->
      match (state_of t e).status with
      | Following i -> Some (Follow_up (e, i))
      | _ -> None)
    (Q.entries q)

(* The first pending entry with the fewest rounds done: round-robin order. *)
let next_in_group t (g : Q.group) =
  let pending =
    List.filter (fun e -> (state_of t e).status = Pending) g.entries
  in
  let fewest =
    List.fold_left (fun m e -> min m (state_of t e).rounds_done) max_int pending
  in
  List.find_opt (fun e -> (state_of t e).rounds_done = fewest) pending

let next q t =
  match following t q with
  | Some a -> a
  | None -> (
      match List.find_map (next_in_group t) q.Q.groups with
      | Some e -> Try e
      | None -> Finished)

let step_of = function
  | Try e -> Some e.Q.step
  | Follow_up (e, i) -> List.nth_opt e.on_pass i
  | Finished -> None

let group_of (q : Q.t) (e : Q.entry) =
  List.find_opt
    (fun (g : Q.group) ->
      List.exists (fun (x : Q.entry) -> x.id = e.id) g.entries)
    q.groups

let update t id f =
  {
    t with
    entries = List.map (fun s -> if s.id = id then f s else s) t.entries;
  }

let after_pass (e : Q.entry) s =
  let status = if e.on_pass = [] then Passed else Following 0 in
  { s with status; tries = s.tries + 1 }

let after_miss ~attempts ~rounds s =
  let tries = s.tries + 1 and in_round = s.tries_in_round + 1 in
  if in_round < attempts then { s with tries; tries_in_round = in_round }
  else
    let rounds_done = s.rounds_done + 1 in
    let status = if rounds_done >= rounds then Spent else Pending in
    { s with tries; tries_in_round = 0; rounds_done; status }

let stopped_with t reason = { t with stopped = Some reason }

let record_try q t (e : Q.entry) = function
  | Pass -> update t e.id (after_pass e)
  | Miss ->
      let rounds =
        Option.fold ~none:1 ~some:(fun g -> g.Q.rounds) (group_of q e)
      in
      update t e.id (after_miss ~attempts:e.attempts ~rounds)
  | Hard why -> stopped_with t (Printf.sprintf "%s: %s" e.id why)
  | Stop_asked -> stopped_with t (e.id ^ ": stopped")

let record_follow_up t (e : Q.entry) i outcome =
  let at = Printf.sprintf "%s on_pass %d" e.id (i + 1) in
  match outcome with
  | Pass ->
      let status =
        if i + 1 >= List.length e.on_pass then Passed else Following (i + 1)
      in
      update t e.id (fun s -> { s with status })
  | Miss -> stopped_with t (at ^ ": failed")
  | Hard why -> stopped_with t (at ^ ": " ^ why)
  | Stop_asked -> stopped_with t (at ^ ": stopped")

let record q t action outcome =
  match action with
  | Try e -> record_try q t e outcome
  | Follow_up (e, i) -> record_follow_up t e i outcome
  | Finished -> t

let contains ~sub s =
  let n = String.length sub and m = String.length s in
  let rec at i = i + n <= m && (String.sub s i n = sub || at (i + 1)) in
  n > 0 && at 0

let classify ~miss_reasons ~exit ~endings =
  if exit = 0 then Pass
  else
    match List.rev endings with
    | last :: _ when List.exists (fun sub -> contains ~sub last) miss_reasons ->
        Miss
    | last :: _ -> Hard (Printf.sprintf "exit %d: %s" exit last)
    | [] -> Hard (Printf.sprintf "exit %d" exit)

let run_by ~pid t = { t with pid = Some pid }
let resumed t = { t with stopped = None }

let status_text = function
  | Pending -> "pending"
  | Following i -> Printf.sprintf "following %d" (i + 1)
  | Passed -> "passed"
  | Spent -> "spent"

let status_of_text text =
  match String.split_on_char ' ' text with
  | [ "pending" ] -> Ok Pending
  | [ "passed" ] -> Ok Passed
  | [ "spent" ] -> Ok Spent
  | [ "following"; n ] -> (
      match int_of_string_opt n with
      | Some n when n >= 1 -> Ok (Following (n - 1))
      | _ -> F.error "queue state: bad status %S" text)
  | _ -> F.error "queue state: bad status %S" text

let entry_line s =
  Printf.sprintf "%-24s %-12s rounds %d, tries %d (%d this round)" s.id
    (status_text s.status) s.rounds_done s.tries s.tries_in_round

let summary t =
  let head = Printf.sprintf "Queue %s (%s)" t.queue_id t.run_id in
  let stop =
    Option.fold ~none:[] ~some:(fun r -> [ "stopped: " ^ r ]) t.stopped
  in
  String.concat "\n" ((head :: List.map entry_line t.entries) @ stop)

let entry_json s =
  `Assoc
    [
      ("id", `String s.id);
      ("status", `String (status_text s.status));
      ("rounds_done", `Int s.rounds_done);
      ("tries_in_round", `Int s.tries_in_round);
      ("tries", `Int s.tries);
    ]

let pid_json t = Option.fold ~none:[] ~some:(fun p -> [ ("pid", `Int p) ]) t.pid

let to_json t =
  `Assoc
    ([
       ("run_id", `String t.run_id);
       ("queue_id", `String t.queue_id);
       ("entries", `List (List.map entry_json t.entries));
       ("stopped", Option.fold ~none:`Null ~some:(fun r -> `String r) t.stopped);
     ]
    @ pid_json t)

let entry_of ~where obj =
  let* id = F.string ~where "id" obj in
  let* text = F.string ~where "status" obj in
  let* status = status_of_text text in
  let* rounds_done = F.int ~where "rounds_done" obj in
  let* tries_in_round = F.int ~where "tries_in_round" obj in
  let+ tries = F.int ~where "tries" obj in
  { id; status; rounds_done; tries_in_round; tries }

let stopped_of ~where obj =
  match F.find "stopped" obj with
  | None | Some `Null -> Ok None
  | Some _ -> F.string_opt ~where "stopped" obj

let pid_of ~where obj =
  match F.find "pid" obj with
  | None | Some `Null -> Ok None
  | Some _ -> Result.map Option.some (F.int ~where "pid" obj)

let of_json json =
  let where = "queue.json: " in
  let* obj = F.as_object where json in
  let* run_id = F.string ~where "run_id" obj in
  let* queue_id = F.string ~where "queue_id" obj in
  let* entries = F.records ~where "entries" obj entry_of in
  let* pid = pid_of ~where obj in
  let+ stopped = stopped_of ~where obj in
  { run_id; queue_id; entries; stopped; pid }
