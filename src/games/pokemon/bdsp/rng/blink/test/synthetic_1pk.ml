(* A synthetic 1PK chamber for the blink tests: a 30 fps player eye NCC stream
   from a seed, and an effect handler that plays those frames to a program.
   Moved unchanged from test_in_chamber_1pk_trigger.ml so the late-refinement
   test plays the same chamber. *)

module BM = Bdsp_rng.Blink_model
module STL = Bdsp_rng.Static_timeline
module XS = Bdsp_rng.Xorshift128

let player_probe_id = "bdsp_eye_player"

(* Synthesizes a 30 fps player eye NCC stream from a 1PK scene starting at
   [start_advance] from [base_state], returning the frame array, ground-truth
   (first_adv, last_adv, next_pk_s), and a gap injected inside the double-blink
   window of blink #3 to test gap handling. *)
let synthesize_1pk_frames ~base_state ~start_advance ~true_period ~first_pk_s
    ~origin_t_ms =
  let rng = XS.create base_state in
  XS.advance rng start_advance;
  let events =
    STL.simulate_from_phase (XS.state rng) ~tick_seconds:true_period
      ~first_player_tick_seconds:0.0 ~first_pokemon_blink_seconds:first_pk_s
      ~duration_seconds:200.0
    |> Result.get_ok
  in
  let player_blinks =
    List.filter_map
      (fun (ev : STL.event) ->
        match ev.actor with
        | STL.Npc 0 when BM.npc_blinks ev.roll -> Some ev
        | _ -> None)
      events
  in
  let dips =
    List.concat_map
      (fun (ev : STL.event) ->
        match BM.npc_blink_type ev.roll with
        | BM.Single -> [ ev.time_seconds ]
        | BM.Double -> [ ev.time_seconds; ev.time_seconds +. 0.28 ])
      player_blinks
    |> Array.of_list
  in
  let fps = 30.0 in
  let frame_dt = 1.0 /. fps in
  let total_frames = int_of_float (ceil (200.0 /. frame_dt)) in
  let cursor = ref 0 in
  let score_at t =
    while !cursor + 1 < Array.length dips && dips.(!cursor) +. 0.12 < t do
      incr cursor
    done;
    let dist = Float.abs (t -. dips.(!cursor)) in
    if dist <= 0.035 then 0.35 else if dist <= 0.065 then 0.60 else 0.90
  in
  let frames =
    Array.init total_frames (fun i ->
        let t_s = float_of_int i *. frame_dt in
        let t_ms = origin_t_ms +. (t_s *. 1000.0) in
        {
          Wire.seq = i + 1;
          t_ms;
          probes =
            [
              ( player_probe_id,
                Wire.Template_ncc { score = score_at t_s; x = 0.46; y = 0.41 }
              );
            ];
        })
  in
  (* Inject a gap shortly after the 3rd player blink to exercise unknown/untyped
     gap handling without breaking unique 1PK identification. *)
  let third = List.nth player_blinks 2 in
  let gap_t_ms = origin_t_ms +. ((third.time_seconds +. 0.25) *. 1000.0) in
  let gap_seq = int_of_float ((third.time_seconds +. 0.25) *. fps) in
  let injected_gap : Wire.gap =
    {
      from_seq = gap_seq;
      to_seq = gap_seq + 3;
      from_t_ms = gap_t_ms;
      to_t_ms = gap_t_ms +. 100.0;
    }
  in
  (frames, player_blinks, injected_gap)

type recorded_action =
  | Submitted of Wire.command list
  | Submitted_at of float * Wire.command list

type script_stats = {
  mutable renew_lease_calls : int;
  mutable actions : recorded_action list;
}

let run_with_frames ~frames ~injected_gaps ~start_t_ms f =
  let idx = ref 0 in
  let current_t_ms = ref start_t_ms in
  let pending_gaps = ref [] in
  let remaining_gaps = ref injected_gaps in
  let stats = { renew_lease_calls = 0; actions = [] } in
  let deliver_gaps seq =
    let due, later =
      List.partition (fun (g : Wire.gap) -> g.to_seq <= seq) !remaining_gaps
    in
    remaining_gaps := later;
    if due <> [] then pending_gaps := !pending_gaps @ due
  in
  let rec step_await ~deadline_ms pred =
    if !idx >= Array.length frames then (
      current_t_ms := deadline_ms;
      let synthetic : Wire.frame =
        { seq = !idx + 1; t_ms = !current_t_ms; probes = [] }
      in
      incr idx;
      if pred synthetic then Effects.Holds synthetic else Effects.Timeout)
    else
      let (frame : Wire.frame) = frames.(!idx) in
      incr idx;
      current_t_ms := frame.t_ms;
      deliver_gaps frame.seq;
      if pred frame then Effects.Holds frame
      else if frame.t_ms >= deadline_ms then Effects.Timeout
      else step_await ~deadline_ms pred
  in
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Subscribe specs ->
        Some
          (fun k ->
            Effect.Deep.continue k
              (List.map (fun (s : Wire.probe_spec) -> s.id) specs))
    | Effects.Unsubscribe ids -> Some (fun k -> Effect.Deep.continue k ids)
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !current_t_ms)
    | Effects.Read -> Some (fun k -> Effect.Deep.continue k None)
    | Effects.Take_gaps ->
        Some
          (fun k ->
            let out = !pending_gaps in
            pending_gaps := [];
            Effect.Deep.continue k out)
    | Effects.Renew_lease _ ->
        Some
          (fun k ->
            stats.renew_lease_calls <- stats.renew_lease_calls + 1;
            Effect.Deep.continue k ())
    | Effects.Await (pred, timeout_ms) ->
        Some
          (fun k ->
            let deadline_ms = !current_t_ms +. float_of_int timeout_ms in
            Effect.Deep.continue k (step_await ~deadline_ms pred))
    | Effects.Submit cmds ->
        Some
          (fun k ->
            stats.actions <- stats.actions @ [ Submitted cmds ];
            Effect.Deep.continue k
              { Wire.batch_id = "sub"; seq = !idx; t_ms = !current_t_ms })
    | Effects.Submit_at (t_ms, cmds) ->
        Some
          (fun k ->
            stats.actions <- stats.actions @ [ Submitted_at (t_ms, cmds) ];
            current_t_ms := Float.max !current_t_ms t_ms;
            Effect.Deep.continue k
              { Wire.batch_id = "sub_at"; seq = !idx; t_ms })
    | _ -> None
  in
  let res = Effect.Deep.try_with f () { effc } in
  (res, stats)
