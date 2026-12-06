type t = { within : 'a. limit_ms:int -> (unit -> 'a) -> 'a option }

(* From every event start and end in the run records (gamepilot-runs, 2026-11-23
   to 12-05, 8983 events): the events that passed took at most 98 s (SV),
   95 s (SwSh), 104 s (PLZA) and 103 s (FRLG) at p95. The longest ordinary
   ones, a walk or a story battle, took 322 s (FRLG 26-seafoam-west-entrance
   to_plateau), 317 s (SV dex_sync), 312 s (SV map_tutorial) and 298 s (SwSh
   pick_and_battle_hop): 7 min leaves 30% over them. An event that legitimately
   runs longer (an RNG wait, a hunt, a level grind) sets its own time_limit_s
   in its plan, with its measured time beside it. *)
let default_s = 420
let code = "event_time_limit"
let ms_per_s = 1_000
let past s = Failure.cause code (Printf.sprintf "ran past its %d s limit" s)

let run { within } ~event_s handler =
  let s = Option.value event_s ~default:default_s in
  match within ~limit_ms:(s * ms_per_s) handler with
  | Some outcome -> outcome
  | None -> Error (past s)
