(** Celadon Game Corner's slot machine below the coins clerk (pret
    CeladonCity_GameCorner bg event SlotMachine7 at (6, 6); the clerk's spot is
    (6, 4)), played 1 coin a spin to lose coins: pret slot_machine.c
    [MainTask_SlotsGameLoop] bets 1 on DPAD_DOWN, spins on A and stops each reel
    on A; B asks to quit (YES first). No reader knows the slot screen, so each
    step waits a fixed time and the Coin Case read after is the check. New here:
    the fork plays no slots. *)

val spin_presses : Wire.command list
(** One spin: DOWN (bet 1), A (spin), A on each of the three reels, the payout
    waited out. *)

val play : log:(string -> unit) -> spins:int -> unit
(** From facing the coins clerk: a step south onto (6, 5) facing the machine,
    YES to "play?", [spins] {!spin_presses} (none when [spins <= 0]), B and YES
    to quit, back to the overworld and a step north, facing the clerk again. *)
