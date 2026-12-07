let wait_cmd wait_ms = [ Wire.Wait { wait_ms } ]

let is_newer_frame last_t_ms (m : Effects.measurements) =
  match !last_t_ms with None -> true | Some prev -> m.t_ms > prev

let await_sight (graph : _ Watch_graph.t) last_t_ms ~timeout_ms =
  match Effects.await ~timeout_ms (is_newer_frame last_t_ms) with
  | Effects.Timeout -> None
  | Effects.Holds m ->
      last_t_ms := Some m.t_ms;
      Some (graph.classify m, m.t_ms)

let read_sight graph pending last_t_ms ~timeout_ms =
  match !pending with
  | Some (m : Effects.measurements) ->
      pending := None;
      last_t_ms := Some m.t_ms;
      Some (graph.Watch_graph.classify m, m.t_ms)
  | None -> await_sight graph last_t_ms ~timeout_ms

let wait_ms ms = if ms > 0 then ignore (Effects.submit (wait_cmd ms))
let send cmds = ignore (Effects.submit cmds)

let make ?first ~log (graph : _ Watch_graph.t) : _ Screen_watch.game_steps =
  let pending = ref first in
  let last_t_ms = ref None in
  {
    read_sight = read_sight graph pending last_t_ms;
    now = Effects.now;
    wait = wait_ms;
    send;
    log;
  }

let with_graph ?first ~log (graph : _ Watch_graph.t) f =
  Effects.with_probes graph.probes (fun () -> f (make ?first ~log graph))
