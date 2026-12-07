module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind
let foreground_flag = "--foreground"
let id_label = "manual"

let argv ~console flags =
  [ "console"; "watch" ] @ flags @ [ "--console"; console; foreground_flag ]

let rec own_flags = function
  | "--console" :: _ :: rest -> own_flags rest
  | a :: rest when a = foreground_flag -> own_flags rest
  | a :: rest -> a :: own_flags rest
  | [] -> []

let log_file ~runs_dir id =
  let dir = Filename.concat runs_dir ".detached" in
  Run_record.make_dirs dir;
  Filename.concat dir (id ^ ".out")

(* The child takes its ID from the environment (Console_hold.run_id); the
   caller's own is put back after. *)
let with_run_id id f =
  let previous = Option.value (Sys.getenv_opt Detach.run_id_env) ~default:"" in
  Unix.putenv Detach.run_id_env id;
  Fun.protect ~finally:(fun () -> Unix.putenv Detach.run_id_env previous) f

let detached ~exe ~runs_dir ~console flags =
  let id = Detach.stamped id_label in
  let log = log_file ~runs_dir id in
  let* () =
    with_run_id id (fun () ->
        Detach.spawn ~exe ~args:(argv ~console flags) ~log)
  in
  Ok (id, log)

let poll_s = 0.2

type started = Up of R.holder | Taken of R.holder | Timed_out

let rec wait_until ~root key deadline =
  match Claim.read ~root key with
  | Claim.Held { holder = { kind = R.Session; daemon = Some _; _ } as h; _ } ->
      Up h
  | Claim.Held { holder = { kind = R.Run; _ } as h; _ } -> Taken h
  | _ when Unix.gettimeofday () > deadline -> Timed_out
  | _ ->
      Unix.sleepf poll_s;
      wait_until ~root key deadline

let wait_for_daemon ~root key ~timeout_s =
  wait_until ~root key (Unix.gettimeofday () +. timeout_s)
