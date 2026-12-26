open Frlg_readers
module J = Json_field
module M = Menu_input

let small = 50
let large = 500

let rec coin_batches total =
  if total >= large then large :: coin_batches (total - large)
  else if total >= small then small :: coin_batches (total - small)
  else []

let ( let* ) = J.( let* )

type purchase = Coins of int | Up_to of int

let max_coins = 9999
let yen_per_coin = 20

let coins_field ~where args =
  let* coins = J.int ~where "coins" args in
  if coins <= 0 || coins mod small <> 0 then
    J.error "%scoins is %d, not a positive multiple of %d." where coins small
  else Ok (Coins coins)

let coins_option = "coins"

let coins_declared : Run_options.declared =
  {
    key = coins_option;
    value = Int_range (1, max_coins);
    presence = Optional;
    doc =
      "coins 21-game-corner-coins fills the Coin Case to (plan: 5600, two \
       Dratini; 2800 for one; 9999 for Porygon, the last coins from slot \
       spins)";
  }

let apply_options options = function
  | Up_to total ->
      Up_to (Option.value ~default:total (Run_options.int options coins_option))
  | Coins n -> Coins n

let up_to_field ~where args =
  let* total = J.int ~where "up_to" args in
  if total <= 0 || total > max_coins then
    J.error "%sup_to is %d, not 1 to %d." where total max_coins
  else Ok (Up_to total)

let coins_of_args ~where args =
  match (J.find "coins" args, J.find "up_to" args) with
  | Some _, Some _ -> J.error "%sgive coins or up_to, not both." where
  | None, Some _ -> up_to_field ~where args
  | _ -> coins_field ~where args

let round_up_to_batch n = (n + small - 1) / small * small

(* The clerk rejects any batch that would push the Coin Case past max_coins. *)
let max_buyable ~held = max 0 (max_coins - held) / small * small

let to_buy ~held = function
  | Coins n -> n
  | Up_to total ->
      let wanted =
        if held >= total then 0 else round_up_to_batch (total - held)
      in
      min wanted (max_buyable ~held)

let describe = function
  | Coins n -> Printf.sprintf "buy %d coins" n
  | Up_to total -> Printf.sprintf "buy coins up to %d" total

let most_yen purchase = to_buy ~held:0 purchase * yen_per_coin

(* pret CeladonCity_GameCorner_PrizeRoom/scripts.inc: each game's prizes and
   their [setvar VAR_TEMP_2], which [ConfirmPrizeMon] checks the Coin Case
   against. *)
type prize = { species : string; coins : int }

let fire_red_prize_table =
  [
    { species = "abra"; coins = 180 };
    { species = "clefairy"; coins = 500 };
    { species = "dratini"; coins = 2800 };
    { species = "scyther"; coins = 5500 };
    { species = "porygon"; coins = max_coins };
  ]

let leaf_green_prize_table =
  [
    { species = "abra"; coins = 120 };
    { species = "clefairy"; coins = 750 };
    { species = "pinsir"; coins = 2500 };
    { species = "dratini"; coins = 4600 };
    { species = "porygon"; coins = 6500 };
  ]

let prize_table options =
  match Run_options.find options Census_ledger.game_option with
  | Some "leafgreen" -> leaf_green_prize_table
  | Some _ | None -> fire_red_prize_table

let fire_red_prizes = List.map (fun p -> p.species) fire_red_prize_table
let prize_slots = List.length fire_red_prizes

let prize_coins ?(options = Run_options.none) row =
  if row < 0 then None
  else
    List.nth_opt (prize_table options) row
    |> Option.map (fun p -> (p.species, p.coins))

let prize_row ~options species =
  match
    List.find_index
      (fun (p : prize) -> p.species = species)
      (prize_table options)
  with
  | Some row -> Ok row
  | None ->
      let game =
        Option.value ~default:"firered"
          (Run_options.find options Census_ledger.game_option)
      in
      J.error "%s is no Game Corner prize in %s" species game

(* The clerk sells no 50 once the Coin Case holds 9,950, and the gamblers'
   gifts come in tens: only a slot machine win, which the Coin Case caps at
   9,999 (pret coins.c [AddCoins]), fills it. *)
let full_case_note cost =
  if cost = max_coins then
    Printf.sprintf
      " (the coins clerk stops at %d; the last coins come from the slots)"
      (max_coins - small + 1)
  else ""

let prize_shortfall ?options ~held row =
  match prize_coins ?options row with
  | Some (species, cost) when held < cost ->
      Some
        (Printf.sprintf
           "prize row %d (%s) costs %d coins; the Coin Case holds %d%s." row
           species cost held (full_case_note cost))
  | Some _ | None -> None

let prize_slot_of_args ~where args =
  let* slot = J.int ~where "slot" args in
  if slot < 0 || slot >= prize_slots then
    J.error "%sslot is %d, not a prize row (0-%d)." where slot (prize_slots - 1)
  else Ok slot

let choice_wait_ms = 1800

(* A, then A on the first page once its arrow shows: the choice box comes. *)
let to_choices ~code what =
  M.press Wire.A;
  ignore (M.await_screen ~code what Dialog.advance_arrow);
  M.press Wire.A ~cooldown_ms:choice_wait_ms

let buy_batch ~log batch =
  to_choices ~code:"coins_no_clerk" "the coins clerk's page";
  if batch = large then M.taps Wire.Down 1;
  M.press Wire.A;
  M.settle_back ~label:(Printf.sprintf "buy %d coins" batch) ~log

let bought ~before ~coins ~after = after >= before + coins

let read_coins ~log when_ =
  match Coin_case.read ~log with
  | Some n -> n
  | None -> M.fail "coins_unread" ("the Coin Case's count " ^ when_ ^ " buying")

let affordable ~money coins = money >= coins * yen_per_coin

let check_money ~log coins =
  match Trainer_card_money.read ~log with
  | None -> M.fail "money_unread" "the Trainer Card's money before buying coins"
  | Some money when not (affordable ~money coins) ->
      M.fail "coins_no_money"
        (Printf.sprintf "%d coins cost $%d; the player has $%d." coins
           (coins * yen_per_coin) money)
  | Some _ -> ()

(* Both counts checked: the clerk's "not enough money" otherwise passes
   unnoticed. *)
let buy_counted ~log ~before coins =
  check_money ~log coins;
  log
    (Printf.sprintf "Game Corner: buy %d coins (the Coin Case holds %d)." coins
       before);
  List.iter (buy_batch ~log) (coin_batches coins);
  let after = read_coins ~log "after" in
  if not (bought ~before ~coins ~after) then
    M.fail "coins_not_bought"
      (Printf.sprintf
         "the Coin Case holds %d, not %d + %d: the clerk sold none or fewer."
         after before coins)

let no_purchase_message ~before = function
  | Up_to total when before < total ->
      Printf.sprintf
        "Game Corner: the Coin Case holds %d; another %d would pass %d." before
        small max_coins
  | _ -> Printf.sprintf "Game Corner: the Coin Case holds %d already." before

let buy_coins ~log purchase =
  let before = read_coins ~log "before" in
  match to_buy ~held:before purchase with
  | 0 -> log (no_purchase_message ~before purchase)
  | coins -> buy_counted ~log ~before coins

(* The prize clerk talks in blue, so his page's arrow is blue, and the arrow
   reader knows only the red one. As the fork: A and its wait, the
   page turned by time; here the text box is checked between. *)
let page_wait_ms = choice_wait_ms

let to_prize_choices () =
  M.press Wire.A ~cooldown_ms:page_wait_ms;
  ignore
    (M.await_screen ~code:"prize_no_clerk" "the prize clerk's page"
       Dialog.dialog_up);
  M.press Wire.A ~cooldown_ms:choice_wait_ms

(* After A on the prize, as the fork (pbf_press_button(A, 160ms, 1200ms)):
   the prize list, itself a selection box, stays up until "So, you want the
   ABRA?" has printed, and the Yes/No wait would take it for the question:
   the A meant for YES would go to the list's last frames. *)
let prize_question_wait_ms = 1200

(* After YES the prize comes with "<player> obtained <mon>!" and the nickname
   question, which a page's A that took YES must not answer: no screen tells
   it from the clerk's own pages, so nothing counts as taken. The clerk's blue
   arrow is unread anyway, so no page gets an A here. *)
let prize_given _ = false

(* New here: the fork claims without reading the coins. The clerk's "You don't
   have enough coins" leaves no prize, which a gift RNG otherwise finds only on
   the party screen, as a missing member (no_member_menu). An unread count
   claims anyway, as before. *)
let check_prize_coins ?options ~log row =
  match Coin_case.read ~log with
  | None -> log "Game Corner: the Coin Case did not read; claiming anyway."
  | Some held ->
      Option.iter
        (M.fail "prize_too_few_coins")
        (prize_shortfall ?options ~held row)

let redeem_prize_mon ~log slot =
  log (Printf.sprintf "Game Corner: redeem prize row %d." slot);
  to_prize_choices ();
  M.taps Wire.Down slot;
  M.press Wire.A ~cooldown_ms:prize_question_wait_ms;
  M.answer_yes ~code:"prize_no_question" ~taken:prize_given
    "the prize's question";
  M.settle_back ~label:"redeem prize" ~log
