module G = Game_corner
module M = Menu_input
module Failure = Pokemon_engine.Failure

let spin_batch = 10
let max_spins = 150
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

(* A win pays coins back, so a batch is at most [spin_batch] and the count is
   re-read before the next: the loop ends only on the residue, never on a
   precomputed spin count. *)
let batch_spins ~held total = min spin_batch (slot_spins ~held total)

let short ~held ~spun total =
  Failure.cause "coins_slots_short"
    (Printf.sprintf
       "the Coin Case holds %d after %d slot spins, not %d: the spins kept \
        winning."
       held spun total)

let play_short steps ~held ~spins total =
  steps.log
    (Printf.sprintf
       "Game Corner: %d coins, %d short of %d, %d over a 50's step; %d 1-coin \
        spins at the slots."
       held (total - held) total (slot_spins ~held total) spins);
  steps.play_slots ~spins

(* A buy, then the slots when the clerk's 50s fall short: each batch re-reads,
   a win may land anywhere. *)
let rec fill_from steps purchase ~spun =
  let held = steps.read_coins () in
  match (G.to_buy ~held purchase, purchase) with
  | n, _ when n > 0 ->
      steps.buy ~before:held n;
      fill_from steps purchase ~spun
  | _, G.Up_to total when held < total ->
      let spins = min (batch_spins ~held total) (max_spins - spun) in
      if spins <= 0 then Error (short ~held ~spun total)
      else (
        play_short steps ~held ~spins total;
        fill_from steps purchase ~spun:(spun + spins))
  | _ -> Ok held

let fill steps purchase = fill_from steps purchase ~spun:0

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
