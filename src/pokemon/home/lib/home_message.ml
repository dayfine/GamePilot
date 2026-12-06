module T = Switch.Timed_press
module M = Home_menus

type game_steps = { dismiss : unit -> bool; log : string -> unit }

let max_presses = 3

let stayed what =
  Printf.sprintf
    "HOME's message box stayed after %d presses of A (%s); Pokémon HOME left \
     open, unsaved"
    max_presses what

let accepted what =
  Printf.sprintf
    "HOME warns that '?' Pokémon will reach fewer games after saving (%s); \
     accepted."
    what

let accept steps ~what =
  let rec go n =
    if n >= max_presses then Error (stayed what)
    else if steps.dismiss () then Ok (steps.log (accepted what))
    else go (n + 1)
  in
  go 0

let appear_ms = 1000
let shows_now = M.message_box

let shows () =
  match Effects.await ~timeout_ms:appear_ms shows_now with
  | Holds _ -> true
  | Timeout -> false

let accept_press : T.t = { button = A; hold_ms = 100; cooldown_ms = 300 }
let close_ms = 1200
let confirm_ms = 300

let gone () =
  match Effects.read () with Some m -> not (shows_now m) | None -> false

(* Gone on two reads apart: the bobbing arrow may miss one frame. *)
let dismiss () =
  T.press accept_press;
  Switch.Switch_presses.wait close_ms;
  gone ()
  &&
  (Switch.Switch_presses.wait confirm_ms;
   gone ())

let live_game_steps ~log = { dismiss; log }
