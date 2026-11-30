module EBR = Bdsp_readers.Eye_blink_reader
module BE = Bdsp_rng.Blink_extraction
module Win = In_chamber_window

type t = {
  target_id : string;
  threshold : float;
  lease_renew_seconds : float;
  start_s : float;
  mutable last_seq : int;
  mutable last_lease_s : float;
  mutable last_check_s : float;
  mutable last_event_count : int;
  mutable samples_rev : BE.match_sample list;
  mutable raw_gaps_rev : Wire.gap list;
}

type blinks = {
  origin : float;
  events : BE.blink_event list;
  gaps : BE.frame_gap list;
}

let ms_per_s = 1000.0
let poll_timeout_ms = 1000
let check_period_s = 1.0
let now_seconds () = Effects.now () /. ms_per_s

let make ~target_id ~threshold ~lease_renew_seconds =
  let start_s = now_seconds () in
  {
    target_id;
    threshold;
    lease_renew_seconds;
    start_s;
    last_seq = -1;
    last_lease_s = start_s;
    last_check_s = start_s;
    last_event_count = 0;
    samples_rev = [];
    raw_gaps_rev = [];
  }

let start_seconds w = w.start_s

let renew_lease_if_due w now_s =
  if now_s -. w.last_lease_s >= w.lease_renew_seconds then (
    Effects.renew_lease ();
    w.last_lease_s <- now_s)

let drain_gaps w =
  let incoming = Effects.take_gaps () in
  List.iter (fun g -> w.raw_gaps_rev <- g :: w.raw_gaps_rev) incoming

let record_frame w (frame : Effects.measurements) =
  w.last_seq <- frame.seq;
  match EBR.score frame w.target_id with
  | None -> ()
  | Some score ->
      let sample : BE.match_sample =
        { timestamp = frame.t_ms /. ms_per_s; score }
      in
      w.samples_rev <- sample :: w.samples_rev

let await_next_frame w =
  let pred (m : Effects.measurements) = m.seq > w.last_seq in
  match Effects.await ~timeout_ms:poll_timeout_ms pred with
  | Effects.Holds frame -> record_frame w frame
  | Effects.Timeout -> ()

let due_for_check w now_s =
  if now_s -. w.last_check_s < check_period_s then false
  else (
    w.last_check_s <- now_s;
    true)

let wire_gaps_of ~origin raw_gaps_rev =
  List.rev_map
    (fun (g : Wire.gap) ->
      {
        BE.start_seconds = (g.from_t_ms /. ms_per_s) -. origin;
        stop_seconds = (g.to_t_ms /. ms_per_s) -. origin;
      })
    raw_gaps_rev

let all_gaps ~origin samples raw_gaps_rev =
  BE.find_frame_gaps ~origin samples @ wire_gaps_of ~origin raw_gaps_rev

let blinks w =
  match List.rev w.samples_rev with
  | [] -> None
  | first :: _ as samples ->
      let origin = first.timestamp in
      let raw = BE.extract_blinks ~origin samples ~threshold:w.threshold in
      let events = BE.group_blinks raw in
      let gaps = all_gaps ~origin samples w.raw_gaps_rev in
      Some { origin; events; gaps }

let last_event_count w = w.last_event_count
let set_last_event_count w n = w.last_event_count <- n

let trim w ~cutoff_s =
  w.samples_rev <-
    List.filter
      (fun (s : BE.match_sample) -> s.timestamp >= cutoff_s)
      w.samples_rev;
  w.raw_gaps_rev <-
    List.filter
      (fun (g : Wire.gap) -> g.to_t_ms /. ms_per_s >= cutoff_s)
      w.raw_gaps_rev;
  w.last_event_count <- 0

let diagnostics w ~tick_seconds =
  match blinks w with
  | None ->
      Win.format_diagnostics ~blinks:[] ~unknown_ticks:[]
        ~gaps:(wire_gaps_of ~origin:w.start_s w.raw_gaps_rev)
  | Some b ->
      let blinks, unknown_ticks, _ =
        Win.build_reid_inputs ~tick_seconds ~gaps:b.gaps b.events
      in
      Win.format_diagnostics ~blinks ~unknown_ticks ~gaps:b.gaps
