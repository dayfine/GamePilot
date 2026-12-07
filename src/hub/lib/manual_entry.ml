type t = {
  mutable session : string;
  ours : bool;
  mutable started_ms : int;
  mutable retried : bool;
  mutable error : string option;
  mutable last_press_ms : int option;
  mutable seen_up : bool;
  mutable leaving : bool;
  mutable driven_port : int option;
  mutable watched_ms : int option;
}

let make ?(seen_up = false) ~now_ms ~session ~ours () =
  {
    session;
    ours;
    started_ms = now_ms;
    retried = false;
    error = None;
    last_press_ms = None;
    seen_up;
    leaving = false;
    driven_port = None;
    watched_ms = None;
  }

type steps = {
  read_claim : unit -> Console_claim.Claim.state;
  session_running : unit -> bool;
  start_error : unit -> string;
  start_session : unit -> (string, string) result;
  now_ms : unit -> int;
  start_ms : int;
}

type phase =
  | Driving of Console_claim.Claim_record.daemon
  | Starting
  | Failed of string
  | Gone

let fail e why =
  e.error <- Some why;
  Failed why

(* The hub's session ended before its daemon came up: started once more, then
   failed with why. *)
let ended_early steps e =
  if e.leaving then Gone
  else if e.retried then fail e (steps.start_error ())
  else
    match steps.start_session () with
    | Error why -> fail e why
    | Ok session ->
        e.session <- session;
        e.started_ms <- steps.now_ms ();
        e.retried <- true;
        Starting

(* No daemon up yet for the console. *)
let waiting steps e =
  let fresh = steps.now_ms () - e.started_ms < steps.start_ms in
  if (not e.ours) || e.seen_up then Gone
  else if not (steps.session_running ()) then ended_early steps e
  else if fresh then Starting
  else Gone

let claim_phase steps e =
  match Manual_claim.daemon ~session:e.session (steps.read_claim ()) with
  | Up d ->
      e.seen_up <- true;
      Driving d
  | Not_up -> waiting steps e
  | Other_holder -> Gone

let phase steps e =
  match e.error with Some why -> Failed why | None -> claim_phase steps e
