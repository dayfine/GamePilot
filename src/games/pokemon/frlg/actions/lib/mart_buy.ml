type game_steps = {
  read_money : unit -> int option;
  read_quantity : unit -> int option;
  ask_how_many : cursor:int -> row:int -> unit;
  tap : Wire.button -> unit;
  confirm : string -> unit;
  wait : int -> unit;
  now_ms : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

let fail ?repeats code detail =
  Error (Pokemon_engine.Failure.cause ?repeats code detail)

let quantity_timeout_ms = 5000
let tap_settle_ms = 800
let max_taps = 40
let reread_ms = 100

(* The money's update after YES: the box redraws as "Here you are!" prints. *)
let paid_timeout_ms = 3000
let total buys = List.fold_left (fun sum b -> sum + Shop_order.cost b) 0 buys

let short_of_money ~money buys =
  let need = total buys in
  if need > money then
    fail ~repeats:true "mart_short_of_money"
      (Printf.sprintf "need $%d, have $%d" need money)
  else Ok ()

let most ~money ~price = min Mart_plan.max_quantity (money / max 1 price)

(* Reads until [accept] holds for a reading or [timeout_ms] passes: the last
   reading either way. *)
let poll steps read ~timeout_ms accept =
  let deadline = steps.now_ms () +. float timeout_ms in
  let rec go () =
    let r = read () in
    if accept r || steps.now_ms () >= deadline then r
    else (
      steps.wait reread_ms;
      go ())
  in
  go ()

let changed_from now = function Some q -> q <> now | None -> false

(* A second look at the target, a moment later. *)
let confirmed steps target =
  steps.wait reread_ms;
  steps.read_quantity () = Some target

let stuck now target =
  fail "mart_quantity"
    (Printf.sprintf "the quantity stays at %d, not %d" now target)

(* One tap, then the box awaited until it shows another number: a tap the box
   dropped leaves it as it was, and the next look taps again. *)
let tap_and_await steps now b =
  steps.tap b;
  ignore
    (poll steps steps.read_quantity ~timeout_ms:tap_settle_ms (changed_from now))

let rec quantity_loop steps ~target ~most taps =
  match steps.read_quantity () with
  | None -> fail "mart_quantity_unread" "the quantity box does not read"
  | Some now when taps >= max_taps -> stuck now target
  | Some now -> (
      match Quantity_box.next_press ~now ~target ~most with
      | None when confirmed steps target -> Ok ()
      | None -> quantity_loop steps ~target ~most (taps + 1)
      | Some b ->
          tap_and_await steps now b;
          quantity_loop steps ~target ~most (taps + 1))

let set_quantity steps ~target ~most = quantity_loop steps ~target ~most 0

let await_quantity steps =
  match
    poll steps steps.read_quantity ~timeout_ms:quantity_timeout_ms
      Option.is_some
  with
  | Some _ -> Ok ()
  | None -> fail "mart_quantity_unread" "the quantity box did not read"

let paid steps ~money (b : Shop_order.buy) =
  let cost = Shop_order.cost b in
  let expected = money - cost in
  match
    poll steps steps.read_money ~timeout_ms:paid_timeout_ms
      (( = ) (Some expected))
  with
  | Some after when after = expected -> Ok after
  | read ->
      fail "mart_not_paid"
        (Printf.sprintf "%d %s: the money went from $%d to %s, not $%d"
           b.quantity b.item money
           (match read with
           | Some m -> "$" ^ string_of_int m
           | None -> "unread")
           expected)

let buy_one steps (cursor, money) (b : Shop_order.buy) =
  steps.ask_how_many ~cursor ~row:b.row;
  let* () = await_quantity steps in
  let* () =
    set_quantity steps ~target:b.quantity ~most:(most ~money ~price:b.price)
  in
  steps.confirm b.item;
  let* after = paid steps ~money b in
  steps.log
    (Printf.sprintf "Mart: bought %d %s for $%d; $%d left." b.quantity b.item
       (Shop_order.cost b) after);
  Ok (b.row, after)

let buy_all steps buys =
  let* money =
    match steps.read_money () with
    | Some m -> Ok m
    | None -> fail "mart_money_unread" "the MONEY box does not read"
  in
  steps.log (Printf.sprintf "Mart: $%d on hand." money);
  let* () = short_of_money ~money buys in
  let rec go state = function
    | [] -> Ok ()
    | b :: rest ->
        let* state = buy_one steps state b in
        go state rest
  in
  go (0, money) buys
