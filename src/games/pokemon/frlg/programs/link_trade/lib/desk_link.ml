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

(* From the Trade Center's door the left console's player goes to the west
   chair, the right's to the east one; the last step north sits down. *)
let seat_taps : Link_trade.role -> Wire.button list = function
  | Left -> [ Up; Left; Up; Up; Up ]
  | Right -> [ Up; Right; Up; Up; Up ]

let seat c ~role () =
  List.iter (walk c) (seat_taps role);
  poll c ~timeout_ms:c.seat_timeout_ms ~label:"seat_at_table" (fun m ->
      if TC.trade_table_shows m then Done () else Continue)
