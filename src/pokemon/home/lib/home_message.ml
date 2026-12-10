module T = Switch.Timed_press
module M = Home_menus
module F = Frame_box

type drop = Landed | Warning | Refused | Not_landed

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

let refusal_error what =
  Printf.sprintf
    "HOME refuses: the group holds Pokémon this game can't take (%s); Pokémon \
     HOME left open, unsaved"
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
    | Refused -> Error (refusal_error what)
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

(* 無法 ("cannot"), the refusal's first two characters (107x55, cut from the
   one-Pokémon refusal), matched on the text's dark ink. The box spans the
   first five characters of line 1: the group's refusal (含有無法送到...)
   starts two characters later. *)
let refusal_id = "home.message_refusal"
let refusal_box : F.t = { x = 285; y = 882; w = 235; h = 70 }

(* The text's grey, (50, 50, 50) at its core; its edges blend into white. *)
let ink_max = 130

let text_ink : Wire.color_range =
  { min = (0, 0, 0); max = (ink_max, ink_max, ink_max) }

let probes template =
  [ F.template_probe ~ink:text_ink refusal_id refusal_box template ]

(* On the test captures under every colour shift, a refusal scores 0.023 at
   most and any other text 0.247 at least: the limit sits between them. *)
let max_refusal_score = 0.1

let refused m =
  Option.fold ~none:false
    ~some:(fun (v, _) -> v <= max_refusal_score)
    (F.score m refusal_id)

let message m = if refused m then Refused else Warning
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
