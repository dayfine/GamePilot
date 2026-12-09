module Order = Sv_rules.Mart_order

type screen = Overworld | Dialog

type game_steps = {
  press : Wire.button -> hold_ms:int -> release_ms:int -> unit;
  watch : timeout_ms:int -> screen option;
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

(* Not the fork's: the list shows within 2.5 s of the A on "I'd like to buy",
   about 1 s of it the A's own release. *)
let open_list_wait_ms = 1500
let fork_quantity_split = 500
let max_quantity = Order.max_quantity
let tens = 10
let press steps b = steps.press b ~hold_ms ~release_ms:button_release_ms
let tap steps b = steps.press b ~hold_ms ~release_ms:dpad_release_ms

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

let pay steps (b : Order.buy) =
  set_quantity steps b.quantity;
  steps.press Wire.A ~hold_ms ~release_ms:quantity_confirm_release_ms;
  steps.press Wire.A ~hold_ms ~release_ms:pay_release_ms;
  press steps Wire.A;
  if watched steps = Some Dialog then press steps Wire.A;
  steps.log
    (Printf.sprintf "Mart: bought %d %s for $%d." b.quantity b.item
       (Order.cost b))

let buy steps (b : Order.buy) =
  press steps Wire.A;
  match watched steps with
  | Some Overworld ->
      Error (steps.failed "mart_in_overworld" "the overworld after a row's A.")
  | Some Dialog ->
      steps.log (Printf.sprintf "Mart: the bag is full of %s; skipped." b.item);
      press steps Wire.B;
      Ok ()
  | None ->
      pay steps b;
      Ok ()

let run steps (order : Order.t) =
  steps.log ("Mart: " ^ Order.to_string order);
  press steps Wire.A;
  steps.wait open_list_wait_ms;
  let rec go from = function
    | [] -> Ok ()
    | (b : Order.buy) :: rest -> (
        move_cursor steps ~from ~row:b.row;
        match buy steps b with Ok () -> go b.row rest | Error _ as e -> e)
  in
  let bought = go 0 order.buys in
  if Result.is_ok bought then
    for _ = 1 to leave_presses do
      press steps Wire.B
    done;
  bought

let screen_of (s : Walk_and_talk.screen) =
  if s.overworld then Some Overworld
  else if s.dialog = Finished then Some Dialog
  else None

let live_watch (steps : Walk_and_talk.game_steps) ~timeout_ms =
  let seen =
    Sv_actions.Story_input.wait_for ~submit:steps.submit ~now:steps.now
      ~read:steps.read_screen ~timeout_ms (fun s ->
        Option.is_some (screen_of s))
  in
  Option.bind seen screen_of

let walk_and_talk_game_steps (steps : Walk_and_talk.game_steps) ~name =
  let prefix line = "SV " ^ name ^ ": " ^ line in
  {
    press =
      (fun b ~hold_ms ~release_ms ->
        steps.submit [ Wire.press ~hold_ms ~cooldown_ms:release_ms [ b ] ]);
    watch = live_watch steps;
    wait = Sv_actions.Story_input.wait steps.submit;
    log = (fun line -> steps.log (prefix line));
    failed =
      (fun kind message -> Engine_run.Failure.cause kind (prefix message));
  }
