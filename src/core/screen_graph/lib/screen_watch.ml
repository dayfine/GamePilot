module WG = Watch_graph

type 'sight game_steps = {
  read_sight : timeout_ms:int -> ('sight * float) option;
  now : unit -> float;
  wait : int -> unit;
  send : Wire.command list -> unit;
  log : string -> unit;
}

let default_read_slice_ms = 500

type 'state loop_state = {
  state : 'state;
  holding : (int * float) option;
  polls : int;
}

let read_slice ~deadline ~now =
  min default_read_slice_ms (max 1 (int_of_float (deadline -. now)))

let wait_remaining steps ~tick_start poll_ms =
  if poll_ms > 0 then
    let elapsed = int_of_float (steps.now () -. tick_start) in
    let remaining = max 0 (poll_ms - elapsed) in
    if remaining > 0 then steps.wait remaining

let find_matching_edge edges sight =
  let rec go idx = function
    | [] -> None
    | (e : _ WG.edge) :: rest ->
        if e.when_sight sight then Some (idx, e) else go (idx + 1) rest
  in
  go 0 edges

let log_transition graph steps state (e : _ WG.edge) =
  match (e.log, e.target) with
  | Some msg, _ -> steps.log msg
  | None, WG.Goto next ->
      steps.log
        (Printf.sprintf "%s: %s -> %s" graph.WG.name (graph.show state)
           (graph.show next))
  | None, WG.Finish _ -> ()

let fire_edge graph steps state (e : _ WG.edge) =
  log_transition graph steps state e;
  if e.after_ms > 0 then steps.wait e.after_ms;
  match e.target with
  | WG.Finish verdict -> `Done verdict
  | WG.Goto next -> `Next { state = next; holding = None; polls = 0 }

let continue_hold steps ~tick_start poll_ms st =
  wait_remaining steps ~tick_start poll_ms;
  `Next st

let handle_hold graph steps ~tick_start ~sight_t_ms st idx e duration_ms poll_ms
    =
  match st.holding with
  | Some (h_idx, since) when h_idx = idx ->
      if sight_t_ms -. since >= duration_ms then
        fire_edge graph steps st.state e
      else continue_hold steps ~tick_start poll_ms st
  | _ ->
      if duration_ms <= 0. then fire_edge graph steps st.state e
      else
        continue_hold steps ~tick_start poll_ms
          { st with holding = Some (idx, sight_t_ms) }

let handle_edge graph steps ~tick_start ~sight_t_ms st idx (e : _ WG.edge) =
  match e.hold with
  | WG.Immediate -> fire_edge graph steps st.state e
  | WG.Hold_ms { duration_ms; poll_ms } ->
      handle_hold graph steps ~tick_start ~sight_t_ms st idx e duration_ms
        poll_ms

let handle_advance steps ~tick_start (node : _ WG.node) st =
  let base = { st with holding = None } in
  match node.advance with
  | WG.Wait ->
      wait_remaining steps ~tick_start node.poll_ms;
      `Next base
  | WG.Press cmds ->
      steps.send cmds;
      wait_remaining steps ~tick_start node.poll_ms;
      `Next base
  | WG.Step f -> (
      let next_polls = st.polls + 1 in
      match f ~poll:next_polls with
      | WG.Continue ->
          wait_remaining steps ~tick_start node.poll_ms;
          `Next { base with polls = next_polls }
      | WG.Immediate_recheck -> `Next { base with polls = next_polls }
      | WG.Stop verdict -> `Done verdict)

let step_sight graph steps ~tick_start st (sight, sight_t_ms) =
  let node = graph.WG.node st.state in
  match find_matching_edge node.edges sight with
  | Some (idx, e) -> handle_edge graph steps ~tick_start ~sight_t_ms st idx e
  | None -> handle_advance steps ~tick_start node st

let step graph steps ~deadline st =
  let tick_start = steps.now () in
  if tick_start >= deadline then `Done (graph.WG.on_timeout st.state)
  else
    let slice = read_slice ~deadline ~now:tick_start in
    match steps.read_sight ~timeout_ms:slice with
    | None -> `Next st
    | Some reading -> step_sight graph steps ~tick_start st reading

let run (graph : _ WG.t) steps =
  let deadline = steps.now () +. graph.timeout_ms in
  let rec loop st =
    match step graph steps ~deadline st with
    | `Done verdict -> verdict
    | `Next next -> loop next
  in
  loop { state = graph.initial; holding = None; polls = 0 }
