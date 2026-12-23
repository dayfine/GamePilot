module TC = Frlg_readers.Trade_center
module Club = Frlg_readers.Cable_club
open Link_input

let ( let* ) = Result.bind
let talk_again_ms = 4000.

type desk = {
  role : Link_trade.role;
  mutable linked : bool;  (** A wireless screen has shown. *)
  mutable last_a : float;  (** When A was last pressed. *)
}

let press_a c d =
  text c Wire.A;
  d.last_a <- Effects.now ()

(* The group menu opens on JOIN GROUP: the left console leads. *)
let group_menu c d =
  (match d.role with Link_trade.Left -> menu c Wire.Down | Right -> ());
  menu c Wire.A

(* The leader waits for "contacted you... Accept?"; the joiner presses A on
   the list (on its first leader) and while awaiting the answer. *)
let link_screen c d m =
  d.linked <- true;
  if Frlg_readers.Dialog.selection_dialog m then press_a c d
  else
    match d.role with
    | Link_trade.Right when Effects.now () -. d.last_a > talk_again_ms ->
        press_a c d
    | _ -> ()

let desk_text c d m =
  match TC.classify m with
  | TC.Black_fade when d.linked -> Done ()
  | TC.Dialog_prompt { yes_no = Some _; _ }
  | TC.Dialog_prompt { advance_arrow = true; _ } ->
      press_a c d;
      Continue
  | TC.Other when Effects.now () -. d.last_a > talk_again_ms ->
      press_a c d;
      Continue
  | _ -> Continue

let desk_step c d m =
  match Club.classify m with
  | Club.Desk_menu ->
      menu c Wire.A;
      Continue
  | Group_menu ->
      group_menu c d;
      Continue
  | Link_screen ->
      link_screen c d m;
      Continue
  | Other -> desk_text c d m

let not_black m = TC.classify m <> TC.Black_fade

let enter c ~role () =
  let d = { role; linked = false; last_a = Effects.now () } in
  press_a c d;
  let* () =
    poll c ~timeout_ms:c.desk_timeout_ms ~label:"enter_desk" (desk_step c d)
  in
  poll c ~timeout_ms:c.screen_timeout_ms ~label:"enter_desk.room" (fun m ->
      if not_black m then Done () else Continue)

let up_to_table = 5

let side : Link_trade.role -> Wire.button = function
  | Left -> Wire.Left
  | Right -> Wire.Right

(* The room drops the first presses while it fades in, so UP goes
   on until the table stops the player, whatever was dropped; then the chair is
   one step to the side and one north. *)
let seat_taps role =
  List.init up_to_table (fun _ -> Wire.Up) @ [ side role; Wire.Up ]

(* Seated, the room's plain view goes: "Please wait", then the trade screen. *)
let sat_down c =
  Result.is_ok
    (poll c ~timeout_ms:c.sit_timeout_ms ~label:"sit" (fun m ->
         if TC.classify m <> TC.Other then Done () else Continue))

(* Still standing, a press was dropped: UP sits when it was the last one and
   does nothing below the table, where the side step is still to do. *)
let sit_again c ~role =
  walk c Wire.Up;
  sat_down c
  ||
  (List.iter (walk c) [ side role; Wire.Up ];
   sat_down c)

let rec sit c ~role ~tries =
  if tries = 0 then Error "seat_at_table: not on the chair"
  else if sit_again c ~role then Ok ()
  else sit c ~role ~tries:(tries - 1)

let seat c ~role () =
  List.iter (walk c) (seat_taps role);
  let* () = if sat_down c then Ok () else sit c ~role ~tries:c.sit_tries in
  poll c ~timeout_ms:c.seat_timeout_ms ~label:"seat_at_table" (fun m ->
      if TC.trade_table_shows m then Done () else Continue)
