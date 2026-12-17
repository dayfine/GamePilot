module G = Sv_rules.Keyframe_gate

type game_steps = {
  read_hits : unit -> G.hit list option;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let limit_ms = 2000.
let inliers hits = List.fold_left (fun n (h : G.hit) -> n + h.inliers) 0 hits

let better best hits =
  match best with
  | Some b when inliers b >= inliers hits -> best
  | _ -> Some hits

let off steps gate best =
  steps.failed "keyframe_pose_off"
    (Printf.sprintf "the key frames do not match here (%s): best reading %s."
       (G.to_string gate)
       (match best with Some hits -> G.hits_text hits | None -> "none"))

let passed steps hits =
  steps.log ("keyframe pose: " ^ G.hits_text hits);
  Ok ()

let rec read_until steps gate ~until streak best =
  if steps.now () >= until then Error (off steps gate best)
  else
    match steps.read_hits () with
    | None -> read_until steps gate ~until streak best
    | Some hits ->
        let streak = G.step gate streak hits in
        if G.reached gate streak then passed steps hits
        else read_until steps gate ~until streak (better best hits)

let check steps (gate : G.t) =
  read_until steps gate ~until:(steps.now () +. limit_ms) G.no_streak None

(* A reading comes every 200 ms; wait a little longer for the next. *)
let reading_wait_ms = 300

let overworld_hits (w : Keyframe_watch.watch) m =
  if Sv_readers.Overworld.shown m then w.read m else None

let differs (w : Keyframe_watch.watch) last m =
  match overworld_hits w m with Some hits -> Some hits <> last | None -> false

let live_read (w : Keyframe_watch.watch) () =
  let last = Option.bind (Effects.read ()) (overworld_hits w) in
  match Effects.await ~timeout_ms:reading_wait_ms (differs w last) with
  | Holds m -> overworld_hits w m
  | Timeout -> last

let live_steps ~log w =
  {
    read_hits = live_read w;
    now = Effects.now;
    failed = (fun code detail -> Engine_run.Failure.cause code detail);
    log;
  }

let live ~log gate =
  match Keyframe_watch.watch gate with
  | Error detail ->
      Error (Engine_run.Failure.cause "missing_landmark_asset" detail)
  | Ok w ->
      let full : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
      let probes = w.probes @ Sv_readers.Overworld.probes ~picture:full in
      Effects.with_probes probes (fun () -> check (live_steps ~log w) gate)
