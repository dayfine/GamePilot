type ('state, 'verdict) target = Goto of 'state | Finish of 'verdict
type hold = Immediate | Hold_ms of { duration_ms : float; poll_ms : int }

type ('state, 'sight, 'verdict) edge = {
  when_sight : 'sight -> bool;
  hold : hold;
  target : ('state, 'verdict) target;
  after_ms : int;
  log : string option;
}

type 'verdict step_outcome = Continue | Immediate_recheck | Stop of 'verdict

type 'verdict advance =
  | Wait
  | Press of Wire.command list
  | Step of (poll:int -> 'verdict step_outcome)

type ('state, 'sight, 'verdict) node = {
  edges : ('state, 'sight, 'verdict) edge list;
  advance : 'verdict advance;
  poll_ms : int;
}

type ('state, 'sight, 'verdict) t = {
  name : string;
  probes : Wire.probe_spec list;
  classify : Wire.frame -> 'sight;
  initial : 'state;
  states : 'state list;
  node : 'state -> ('state, 'sight, 'verdict) node;
  timeout_ms : float;
  on_timeout : 'state -> 'verdict;
  show : 'state -> string;
}

let edge ?(hold = Immediate) ?(after_ms = 0) ?log when_sight target =
  { when_sight; hold; target; after_ms; log }

let check_timeout graph =
  if graph.timeout_ms > 0. then Ok ()
  else Error (Printf.sprintf "%s: timeout_ms must be positive" graph.name)

let check_initial graph =
  if List.mem graph.initial graph.states then Ok ()
  else
    Error
      (Printf.sprintf "%s: initial state %s is not in states" graph.name
         (graph.show graph.initial))

let check_edge_target graph state = function
  | Finish _ -> Ok ()
  | Goto next when List.mem next graph.states -> Ok ()
  | Goto next ->
      Error
        (Printf.sprintf "%s: edge from %s leads to %s, which is not in states"
           graph.name (graph.show state) (graph.show next))

let check_edge graph state e =
  match e.hold with
  | Hold_ms { duration_ms; _ } when duration_ms < 0. ->
      Error
        (Printf.sprintf "%s: negative hold duration on state %s" graph.name
           (graph.show state))
  | Hold_ms { poll_ms; _ } when poll_ms < 0 ->
      Error
        (Printf.sprintf "%s: negative hold poll_ms on state %s" graph.name
           (graph.show state))
  | _ when e.after_ms < 0 ->
      Error
        (Printf.sprintf "%s: negative after_ms on state %s" graph.name
           (graph.show state))
  | _ -> check_edge_target graph state e.target

let check_node_edges graph state =
  let n = graph.node state in
  if n.poll_ms < 0 then
    Error
      (Printf.sprintf "%s: negative poll_ms on state %s" graph.name
         (graph.show state))
  else
    List.fold_left
      (fun acc e -> Result.bind acc (fun () -> check_edge graph state e))
      (Ok ()) n.edges

let is_finish e = match e.target with Finish _ -> true | Goto _ -> false

let unvisited_goto visited e =
  match e.target with
  | Goto n when not (List.mem n visited) -> Some n
  | _ -> None

let can_reach_finish graph start =
  let rec bfs visited = function
    | [] -> false
    | s :: rest ->
        let edges = (graph.node s).edges in
        if List.exists is_finish edges then true
        else
          let nexts = List.filter_map (unvisited_goto visited) edges in
          bfs (nexts @ visited) (rest @ nexts)
  in
  bfs [ start ] [ start ]

let check_reaches_finish graph state =
  if can_reach_finish graph state then Ok ()
  else
    Error
      (Printf.sprintf "%s: state %s cannot reach any Finish verdict" graph.name
         (graph.show state))

let check_state graph state =
  let ( let* ) = Result.bind in
  let* () = check_node_edges graph state in
  check_reaches_finish graph state

let check graph =
  let ( let* ) = Result.bind in
  let* () = check_timeout graph in
  let* () = check_initial graph in
  List.fold_left
    (fun acc s -> Result.bind acc (fun () -> check_state graph s))
    (Ok ()) graph.states
