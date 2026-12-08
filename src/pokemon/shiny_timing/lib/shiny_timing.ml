type verdict = Shiny | Not_shiny | Unknown

type thresholds = {
  shiny_delay_ms : float;
  min_margin_ms : float;
  max_margin_ms : float;
}

let gap_since ~t_ms = function
  | Some start_ms when t_ms >= start_ms -> Some (t_ms -. start_ms)
  | _ -> None

let classify_ms ~thresholds ~finished duration_ms =
  if not finished then Unknown
  else
    match duration_ms with
    | None -> Unknown
    | Some ms ->
        let lo = thresholds.shiny_delay_ms -. thresholds.min_margin_ms in
        let hi = thresholds.shiny_delay_ms +. thresholds.max_margin_ms in
        if ms >= lo && ms <= hi then Shiny else Not_shiny

let verdict_to_string = function
  | Shiny -> "shiny"
  | Not_shiny -> "not_shiny"
  | Unknown -> "unknown"

let format_ms = function
  | None -> "none"
  | Some ms -> Printf.sprintf "%.0fms" ms

let advance_frame ~step ~is_finished state frame =
  let next = step ~frame !state in
  state := next;
  is_finished next

let detect ~probes ~timeout_ms ~init ~step ~is_finished ~classify () =
  let state = ref init in
  let watch () =
    ignore
      (Effects.await ~timeout_ms (advance_frame ~step ~is_finished state)
        : Effects.awaited)
  in
  Effects.with_probes probes watch;
  classify !state
