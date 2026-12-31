module TC = Frlg_readers.Trade_center

type config = {
  hold_ms : int;
  walk_gap_ms : int;
  menu_gap_ms : int;
  text_gap_ms : int;
  desk_timeout_ms : int;
  seat_timeout_ms : int;
  sit_timeout_ms : int;
  sit_tries : int;
  screen_timeout_ms : int;
  trade_timeout_ms : int;
  door_timeout_ms : int;
  door_tries : int;
  leave_timeout_ms : int;
  poll_ms : int;
  max_cursor_steps : int;
}

(* Presses 300 ms apart are dropped now and then on the Switch, 800 ms apart
   never: every gap here is at least 600 ms. *)
let default_config =
  {
    hold_ms = 100;
    walk_gap_ms = 600;
    menu_gap_ms = 700;
    text_gap_ms = 900;
    desk_timeout_ms = 120_000;
    seat_timeout_ms = 90_000;
    sit_timeout_ms = 5_000;
    sit_tries = 2;
    screen_timeout_ms = 30_000;
    trade_timeout_ms = 150_000;
    door_timeout_ms = 5_000;
    door_tries = 2;
    leave_timeout_ms = 90_000;
    poll_ms = 1000;
    max_cursor_steps = 12;
  }

let press c ~gap btn =
  ignore
    (Effects.submit [ Wire.press ~hold_ms:c.hold_ms ~cooldown_ms:gap [ btn ] ])

let walk c btn = press c ~gap:c.walk_gap_ms btn
let menu c btn = press c ~gap:c.menu_gap_ms btn
let text c btn = press c ~gap:c.text_gap_ms btn

(* Below the daemon's 60 s input lease TTL so long waits keep the lease alive
   even while frames stream normally. *)
let lease_renew_ms = 20_000.

let maybe_renew_lease last_lease =
  let now = Effects.now () in
  if now -. !last_lease >= lease_renew_ms then (
    Effects.renew_lease ();
    last_lease := now)

(* The next frame after [seen] (each poll keeps its own: the two consoles
   poll at once). *)
let next_frame c seen =
  let last = !seen in
  match
    Effects.await ~timeout_ms:c.poll_ms (fun (m : Effects.measurements) ->
        m.seq > last)
  with
  | Effects.Holds m ->
      seen := m.seq;
      Some m
  | Effects.Timeout ->
      Effects.renew_lease ();
      None

type 'a step = Done of 'a | Continue | Fail of string

let poll c ~timeout_ms ~label step =
  let start = Effects.now () in
  let deadline = start +. float_of_int timeout_ms in
  let last_lease = ref start in
  let seen = ref (-1) in
  let rec loop () =
    if Effects.now () > deadline then Error (label ^ ": timed out")
    else (
      maybe_renew_lease last_lease;
      match next_frame c seen with
      | None ->
          last_lease := Effects.now ();
          loop ()
      | Some m -> (
          maybe_renew_lease last_lease;
          match step m with
          | Done v -> Ok v
          | Fail e -> Error (label ^ ": " ^ e)
          | Continue -> loop ()))
  in
  loop ()

let dedup specs =
  let seen = Hashtbl.create (List.length specs) in
  List.filter
    (fun (p : Wire.probe_spec) ->
      if Hashtbl.mem seen p.id then false
      else (
        Hashtbl.add seen p.id ();
        true))
    specs

let probes =
  dedup
    (TC.probes @ Frlg_readers.Cable_club.probes
   @ Frlg_readers.Upstairs_column.probes)
