open Frlg_readers
module M = Menu_input
module Text = Frlg_text

let how_many_wait_ms = 2500

(* As the fork's open_buy_list(): A, then 2 s for "May I help you?" and its
   BUY/SELL/SEE YA! box to take presses, then A on BUY and 2 s for the list
   to take the cursor. An A sent as the text box shows only finishes the text,
   and a tap sent as the money box shows is dropped. *)
let clerk_menu_wait_ms = 2000

(* The list back, with no text box over it. *)
let list_back m = Money_box.money_box m && not (Dialog.dialog_up m)

(* The quantity box, the price's Yes/No and the list back, as buying and
   selling both take them, [what] naming the item for a failure. *)
let quantity_and_confirm ~back ~back_name what quantity =
  (* Both A's until their screen shows: the list back from a purchase takes no
     A for a moment (the quantity's UP taps would then move the cursor), and
     the quantity box can drop its A. *)
  M.press_until ~max_presses:3 ~code:"mart_no_quantity" "the quantity box"
    Wire.A ~cooldown_ms:how_many_wait_ms Dialog.dialog_up;
  (* The box takes taps only once its text is out: taps sent as the text box
     showed were dropped (40 of 100 Retro Mail bought). *)
  ignore (Effects.submit [ Wire.Wait { wait_ms = how_many_wait_ms } ]);
  let right, up = Mart_plan.quantity_presses quantity in
  M.taps Wire.Right right;
  M.taps Wire.Up up;
  Effects.with_probes Dialog.yes_no_probes (fun () ->
      M.press_until ~max_presses:3 ~code:"mart_no_confirm"
        ("the price of " ^ what) Wire.A ~cooldown_ms:how_many_wait_ms (fun m ->
          Dialog.yes_no_cursor m <> None));
  M.answer_yes ~code:"mart_no_confirm" ~taken:back ("the price of " ^ what);
  M.press_until ~code:"mart_not_back" back_name Wire.A
    ~cooldown_ms:M.screen_timeout_ms back

let small_glyphs () = Text_data.small_glyphs ()

let read_money_once () =
  Text.Number_reading.read_right_aligned
    ~max_score:Text.Number_reading.small_max_score (small_glyphs ())
    Text.Mart_lines.money_digit ~max_cells:Text.Mart_lines.money_max_digits

(* Twice alike: the box redraws as a purchase's text prints. *)
let read_money () =
  match read_money_once () with
  | Some m when read_money_once () = Some m -> Some m
  | _ -> None

(* Both cells or nothing: a cell that does not read would turn "36" into 3. *)
let read_quantity () =
  let cells =
    Text.Number_reading.read_cells ~max_score:Text.Mart_lines.quantity_max_score
      (small_glyphs ()) Text.Mart_lines.quantity_digit
      ~max_cells:Text.Mart_lines.quantity_digits
  in
  if List.length cells = Text.Mart_lines.quantity_digits then
    int_of_string_opt (String.concat "" cells)
  else None

let ask_how_many ~cursor ~row =
  M.moves ~from:cursor ~to_:row;
  M.press_until ~max_presses:3 ~code:"mart_no_quantity" "the quantity box"
    Wire.A ~cooldown_ms:how_many_wait_ms Dialog.dialog_up

let confirm what =
  Effects.with_probes Dialog.yes_no_probes (fun () ->
      M.press_until ~max_presses:3 ~code:"mart_no_confirm"
        ("the price of " ^ what) Wire.A ~cooldown_ms:how_many_wait_ms (fun m ->
          Dialog.yes_no_cursor m <> None));
  M.answer_yes ~code:"mart_no_confirm" ~taken:list_back ("the price of " ^ what);
  M.press_until ~code:"mart_not_back" "the BUY list" Wire.A
    ~cooldown_ms:M.screen_timeout_ms list_back

let console_game_steps ~log : Mart_buy.game_steps =
  {
    read_money;
    read_quantity;
    ask_how_many;
    tap = (fun b -> M.taps b 1);
    confirm;
    wait = Switch.Switch_presses.wait;
    now_ms = Effects.now;
    log;
  }

let run ~log stock (plan : Mart_plan.t) =
  let buys = Mart_plan.buys stock plan in
  log ("Mart (" ^ plan.map ^ "): " ^ Mart_plan.buys_to_string buys);
  if buys <> [] then (
    M.press Wire.A ~cooldown_ms:clerk_menu_wait_ms;
    ignore
      (M.await_screen ~code:"mart_no_clerk" "the clerk's menu" Dialog.dialog_up);
    M.press Wire.A ~cooldown_ms:clerk_menu_wait_ms;
    ignore (M.await_screen ~code:"mart_no_buy_list" "the BUY list" list_back);
    M.raise_error (Mart_buy.buy_all (console_game_steps ~log) buys);
    M.close "the BUY list" Money_box.money_box;
    M.settle_back ~label:"leave the Mart" ~log)
