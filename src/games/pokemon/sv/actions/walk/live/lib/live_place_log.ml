module Belief = Sv_place.Place_belief
module Estimate = Sv_place.Walk_estimate
module Landing = Sv_place.Flee_landing

(** Who judges the places of the walk that runs. *)
type walk =
  | No_walk
  | Led of Estimate.t ref  (** the walk itself *)
  | Only_logged of Estimate.t ref  (** the log, by the walk's sticks *)

type t = {
  reader : Place_reader.t;
  log : string -> unit;
  mutable walk : walk;
  mutable own : Belief.t;
      (** by the log's judging, of the walks that are only logged *)
  mutable last_seq : int option;
  mutable waiting : Place_reader.reading list;  (** not logged, newest first *)
  mutable verdicts : Belief.verdict list;  (** on those *)
  mutable heard_ms : float;  (** the picture of the last verdict *)
  mutable fought : bool;
  mutable told_no_maps : bool;
}

let origin = Sv_motion.Walk_pose.origin

let make reader ~log =
  {
    reader;
    log;
    walk = No_walk;
    own = Belief.start ~t_ms:0. origin;
    last_seq = None;
    waiting = [];
    verdicts = [];
    heard_ms = Float.neg_infinity;
    fought = false;
    told_no_maps = false;
  }

let sticks t : Belief.sticks =
  let sent =
    match t.walk with
    | No_walk -> Sv_motion.Sent_sticks.none
    | Led estimate | Only_logged estimate -> Estimate.sticks !estimate
  in
  { motion = Sv_motion.Motion.on_foot; sent }

let at t ~t_ms =
  match t.walk with
  | Led estimate -> Estimate.at !estimate ~t_ms
  | No_walk | Only_logged _ -> Belief.at (sticks t) t.own ~t_ms

(* The walk judges a picture after the log has seen it, and one at a frame at
   most: its last verdict, asked for at each frame, misses none. *)
let hear_verdict t =
  let last =
    match t.walk with
    | Led estimate -> Estimate.last_verdict !estimate
    | No_walk | Only_logged _ -> Belief.last_verdict t.own
  in
  match last with
  | Some verdict when verdict.picture.taken_ms > t.heard_ms ->
      t.heard_ms <- verdict.picture.taken_ms;
      t.verdicts <- verdict :: t.verdicts
  | Some _ | None -> ()

let verdict_on t (reading : Place_reader.reading) =
  List.find_opt
    (fun (v : Belief.verdict) -> v.picture.taken_ms = reading.seen.t_ms)
    t.verdicts

let told t (reading : Place_reader.reading) : Sv_place.Place_log.told =
  match (reading.place, verdict_on t reading) with
  | Error why, _ -> Unread why
  | Ok place, None -> Passed_over place
  | Ok place, Some { due; believed = Some _; _ } -> Believed { place; due }
  | Ok place, Some { due; believed = None; _ } -> Unexpected { place; due }

let log_reading t (reading : Place_reader.reading) =
  if Result.is_ok reading.place || reading.covered then (
    t.told_no_maps <- false;
    t.log
      (Sv_place.Place_log.line ~maps:reading.maps reading.seen (told t reading)))
  else (
    if not t.told_no_maps then
      t.log (Printf.sprintf "place at %.0f ms: no maps here" reading.seen.t_ms);
    t.told_no_maps <- true)

(* The readings from the newest place on, when the walk may still judge it. *)
let rec not_judged t : Place_reader.reading list -> _ = function
  | [] -> []
  | ({ place = Error _; _ } as reading) :: older -> (
      match not_judged t older with [] -> [] | kept -> reading :: kept)
  | reading :: _ -> if verdict_on t reading = None then [ reading ] else []

let log_but t kept =
  let logged = List.length t.waiting - List.length kept in
  List.rev t.waiting
  |> List.filteri (fun i _ -> i < logged)
  |> List.iter (log_reading t);
  t.waiting <- kept;
  t.verdicts <- []

let log_all t =
  hear_verdict t;
  log_but t []

let another_walk t (walk : Sv_dodging.Frame_listener.walk) =
  log_all t;
  let t_ms = Effects.now () in
  t.own <- Belief.start ~t_ms (at t ~t_ms);
  t.walk <-
    (if Place_reader.leads t.reader walk then Led walk.estimate
     else Only_logged walk.estimate)

let begins t (walk : Sv_dodging.Frame_listener.walk) =
  (match t.walk with
  | (Led estimate | Only_logged estimate) when estimate == walk.estimate -> ()
  | No_walk | Led _ | Only_logged _ -> another_walk t walk);
  match t.walk with
  | No_walk | Led _ -> ()
  | Only_logged _ ->
      let count : Place_reader.count =
        { at = at t; course = (fun ~t_ms:_ -> None) }
      in
      Place_reader.choose_maps t.reader count

let judge_own t (reading : Place_reader.reading) =
  match (t.walk, reading.place) with
  | Only_logged _, Ok place ->
      let taken_ms = reading.seen.t_ms and read_ms = reading.read_ms in
      let own, _ = Belief.look (sticks t) t.own { taken_ms; read_ms; place } in
      t.own <- own
  | _ -> ()

let saw t m =
  if Option.is_some (Sv_readers.Battle_menu.read m) then t.fought <- true;
  hear_verdict t;
  match Place_reader.newest t.reader m with
  | Some reading when t.last_seq <> Some reading.seen.seq ->
      t.last_seq <- Some reading.seen.seq;
      t.waiting <- reading :: t.waiting;
      judge_own t reading
  | Some _ | None -> ()

let after_battle t =
  let t_ms = Effects.now () in
  let landing = Landing.counted (at t ~t_ms) in
  t.own <- Belief.start ~error:landing.off.error ~t_ms landing.place;
  t.fought <- false

let ended t () =
  hear_verdict t;
  if t.fought then (
    log_but t [];
    after_battle t)
  else log_but t (not_judged t t.waiting)

let no_probes () = []

let beside reader ~log f =
  match reader with
  | None -> f []
  | Some reader ->
      let t = make reader ~log in
      let listener : Sv_dodging.Frame_listener.t =
        { probes = no_probes; begins = begins t; saw = saw t; ended = ended t }
      in
      let result = f [ Place_reader.listener reader; listener ] in
      log_all t;
      result
