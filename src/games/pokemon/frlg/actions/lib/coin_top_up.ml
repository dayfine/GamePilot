module G = Game_corner
module M = Menu_input
module Failure = Pokemon_engine.Failure

let max_slot_rounds = 5
let small = 50

(* Losing 1-coin spins lower the count by 1 and the clerk's lots keep it the
   same mod 50: the fewest spins are those that bring it to [total]'s residue,
   whichever order the buys and spins come in. *)
let slot_spins ~held total = (((held - total) mod small) + small) mod small

type game_steps = {
  read_coins : unit -> int;
  buy : before:int -> int -> unit;
  play_slots : spins:int -> unit;
  log : string -> unit;
}

let short ~held total =
  Failure.cause "coins_slots_short"
    (Printf.sprintf
       "the Coin Case holds %d after %d slot rounds, not %d: the spins kept \
        winning."
       held max_slot_rounds total)

let play_short steps ~held total =
  let spins = slot_spins ~held total in
  steps.log
    (Printf.sprintf
       "Game Corner: %d coins, %d short of %d; %d 1-coin spins at the slots."
       held (total - held) total spins);
  steps.play_slots ~spins

(* A buy, then the slots when the clerk's 50s fall short: each round re-reads,
   a win may land anywhere. *)
let rec fill_from steps purchase ~rounds =
  let held = steps.read_coins () in
  match (G.to_buy ~held purchase, purchase) with
  | n, _ when n > 0 ->
      steps.buy ~before:held n;
      fill_from steps purchase ~rounds
  | _, G.Up_to total when held < total && rounds >= max_slot_rounds ->
      Error (short ~held total)
  | _, G.Up_to total when held < total ->
      play_short steps ~held total;
      fill_from steps purchase ~rounds:(rounds + 1)
  | _ -> Ok held

let fill steps purchase = fill_from steps purchase ~rounds:0

let buy_coins ~log purchase =
  let steps =
    {
      read_coins = (fun () -> G.read_coins ~log "before");
      buy = (fun ~before n -> G.buy_counted ~log ~before n);
      play_slots = (fun ~spins -> Slot_machine.play ~log ~spins);
      log;
    }
  in
  match fill steps purchase with
  | Ok held -> log (Printf.sprintf "Game Corner: the Coin Case holds %d." held)
  | Error cause -> M.raise_error (Error cause)
