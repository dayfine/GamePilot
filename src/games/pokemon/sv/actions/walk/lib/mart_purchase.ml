module Order = Sv_rules.Mart_order

type screen = Overworld | Dialog

type game_steps = {
  press : Wire.button -> hold_ms:int -> release_ms:int -> unit;
  watch : timeout_ms:int -> screen option;
  clerk_on_buy : unit -> bool;
  list_row : timeout_ms:int -> int option;
  wait : int -> unit;
  log : string -> unit;
  failed : string -> string -> Engine_run.Failure.cause;
}

(* The fork's timings, ms. *)
let hold_ms = 160
let button_release_ms = 840
let dpad_release_ms = 80
let quantity_confirm_release_ms = 1000
let pay_release_ms = 1840
let watch_ms = 2000
let after_watch_ms = 50
let leave_presses = 5

(* Not the fork's: the list shows within 2.5 s of the A on "I'd like to buy";
   a line starts on the list (shown within 1 s), and a purchase ends on it
   again (within 2.5 s of the fork's last watch). *)
let open_list_ms = 2500
let list_before_line_ms = 1000
let list_after_pay_ms = 2500
let fork_quantity_split = 500
let max_quantity = Order.max_quantity
let tens = 10
let press steps b = steps.press b ~hold_ms ~release_ms:button_release_ms
let tap steps b = steps.press b ~hold_ms ~release_ms:dpad_release_ms
let ( let* ) = Result.bind

let quantity_presses n =
  let runs =
    if n <= fork_quantity_split then
      let right = (n - 1) / tens in
      [ (Wire.Right, right); (Wire.Up, n - 1 - (right * tens)) ]
    else
      let left = (max_quantity - n) / tens in
      [ (Wire.Left, 1 + left); (Wire.Down, max_quantity - n - (left * tens)) ]
  in
  List.filter (fun (_, count) -> count > 0) runs

let watched steps =
  let seen = steps.watch ~timeout_ms:watch_ms in
  steps.wait after_watch_ms;
  seen

(* The cursor from [from] to [row], at the fork's 160 ms and 840 ms a row. *)
let move_cursor steps ~from ~row =
  let b, count =
    if row >= from then (Wire.Down, row - from) else (Up, from - row)
  in
  for _ = 1 to count do
    press steps b
  done

let set_quantity steps n =
  List.iter
    (fun (b, count) ->
      for _ = 1 to count do
        tap steps b
      done)
    (quantity_presses n)

let on_list steps ~timeout_ms ~before =
  match steps.list_row ~timeout_ms with
  | Some _ -> Ok ()
  | None ->
      Error
        (steps.failed "mart_no_list"
           (Printf.sprintf "the buying list does not show %s." before))

let bought_line (b : Order.buy) =
  Printf.sprintf "Mart: bought %d %s for $%d." b.quantity b.item (Order.cost b)

let not_bought (b : Order.buy) =
  Printf.sprintf
    "the buying list does not come back after paying for %d %s; not counted as \
     bought."
    b.quantity b.item

(* Bought only on the list again after paying. *)
let confirm steps (b : Order.buy) =
  match steps.list_row ~timeout_ms:list_after_pay_ms with
  | Some _ -> Ok (steps.log (bought_line b))
  | None -> Error (steps.failed "mart_not_bought" (not_bought b))

let pay steps (b : Order.buy) =
  set_quantity steps b.quantity;
  steps.press Wire.A ~hold_ms ~release_ms:quantity_confirm_release_ms;
  steps.press Wire.A ~hold_ms ~release_ms:pay_release_ms;
  press steps Wire.A;
  if watched steps = Some Dialog then press steps Wire.A;
  confirm steps b

(* The row's A, the list shown just before it: a dialog then is the fork's
   full bag. *)
let buy steps (b : Order.buy) =
  press steps Wire.A;
  match watched steps with
  | Some Overworld ->
      Error (steps.failed "mart_in_overworld" "the overworld after a row's A.")
  | Some Dialog ->
      steps.log (Printf.sprintf "Mart: the bag is full of %s; skipped." b.item);
      press steps Wire.B;
      Ok ()
  | None -> pay steps b

let rec buy_lines steps ~from = function
  | [] -> Ok ()
  | (b : Order.buy) :: rest ->
      let* () =
        on_list steps ~timeout_ms:list_before_line_ms
          ~before:("before buying " ^ b.item)
      in
      move_cursor steps ~from ~row:b.row;
      let* () = buy steps b in
      buy_lines steps ~from:b.row rest

(* Fails without a press off the clerk's menu; each line starts on the list.
   The fork's "Stuck in Overworld" is [mart_in_overworld]. *)
let run steps (order : Order.t) =
  steps.log ("Mart: " ^ Order.to_string order);
  if not (steps.clerk_on_buy ()) then
    Error
      (steps.failed "mart_not_at_clerk"
         "the clerk's menu on \"I'd like to buy\" does not show.")
  else (
    press steps Wire.A;
    let* () =
      on_list steps ~timeout_ms:open_list_ms
        ~before:"after the A on \"I'd like to buy\""
    in
    let* () = buy_lines steps ~from:0 order.buys in
    for _ = 1 to leave_presses do
      press steps Wire.B
    done;
    Ok ())

(* The fork lists its watchers overworld first. *)
let screen_of m =
  if Sv_readers.Overworld.shown m then Some Overworld
  else if Sv_readers.Dialog_box.read m = Finished then Some Dialog
  else None

let first_within (steps : Walk_and_talk.game_steps) ~timeout_ms read =
  let seen =
    Sv_actions.Story_input.wait_for ~submit:steps.submit ~now:steps.now
      ~read:Switch.Fresh_frame.read ~timeout_ms (fun m ->
        Option.is_some (Option.bind m read))
  in
  Option.bind (Option.join seen) read

let live_game_steps (steps : Walk_and_talk.game_steps) ~name =
  let prefix line = "SV " ^ name ^ ": " ^ line in
  {
    press =
      (fun b ~hold_ms ~release_ms ->
        steps.submit [ Wire.press ~hold_ms ~cooldown_ms:release_ms [ b ] ]);
    watch = (fun ~timeout_ms -> first_within steps ~timeout_ms screen_of);
    clerk_on_buy =
      (fun () ->
        Option.fold ~none:false ~some:Sv_readers.Mart_screens.clerk_on_buy
          (Switch.Fresh_frame.read ()));
    list_row =
      (fun ~timeout_ms ->
        first_within steps ~timeout_ms Sv_readers.Mart_screens.list_row);
    wait = Sv_actions.Story_input.wait steps.submit;
    log = (fun line -> steps.log (prefix line));
    failed =
      (fun kind message -> Engine_run.Failure.cause kind (prefix message));
  }

let run_in_checkpoint steps ~picture ~name order =
  Effects.with_probes (Sv_readers.Mart_screens.probes ~picture) (fun () ->
      run (live_game_steps steps ~name) order)
