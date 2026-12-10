module T = Switch.Timed_press
module M = Home_menus

type drop = Landed | Warning | Not_landed

type game_steps = {
  await_drop : unit -> drop;
  drop : unit -> unit;
  dismiss : unit -> bool;
  log : string -> unit;
}

let max_presses = 3
let max_drops = 3
let ( let* ) = Result.bind

let stayed what =
  Printf.sprintf
    "HOME's message box stayed after %d presses of A (%s); Pokémon HOME left \
     open, unsaved"
    max_presses what

let came_back what =
  Printf.sprintf
    "HOME's message box showed again with no new drop (%s); Pokémon HOME left \
     open, unsaved"
    what

let accepted ~what =
  Printf.sprintf
    "HOME warns that '?' Pokémon will reach fewer games after saving (%s); \
     accepted."
    what

let still_held ~what ~drops =
  Printf.sprintf
    "The group is still held after the warning (%s); A to drop it again \
     (%d/%d)."
    what (drops + 1) max_drops

let accept steps ~what =
  let rec go n =
    if n >= max_presses then Error (stayed what)
    else if steps.dismiss () then Ok (steps.log (accepted ~what))
    else go (n + 1)
  in
  go 0

(* [drops] As pressed so far, [accepts] warnings answered: one warning per
   drop; a group still held after one is dropped again, [max_drops] in all. A
   group that never lands is left to the caller's check. *)
let settle_drop steps ~what =
  let rec go ~drops ~accepts =
    match steps.await_drop () with
    | Landed -> Ok ()
    | Warning when accepts < drops ->
        let* () = accept steps ~what in
        go ~drops ~accepts:(accepts + 1)
    | Warning -> Error (came_back what)
    | Not_landed when accepts > 0 && drops < max_drops ->
        steps.log (still_held ~what ~drops);
        steps.drop ();
        go ~drops:(drops + 1) ~accepts
    | Not_landed -> Ok ()
  in
  go ~drops:1 ~accepts:0

let shows_now = M.message_box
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
