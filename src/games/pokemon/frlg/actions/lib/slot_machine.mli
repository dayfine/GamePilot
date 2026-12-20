(** Celadon Game Corner's slot machine below the coins clerk (pret
    CeladonCity_GameCorner bg event SlotMachine7 at (6, 6), which answers only a
    player facing west, so from its seat (7, 6); the clerk's spot is (6, 4)),
    played 1 coin a spin to lose coins: pret slot_machine.c
    [MainTask_SlotsGameLoop] bets 1 on DPAD_DOWN, spins on A and stops each reel
    on A; B asks to quit (YES first). No reader knows the slot screen, so each
    step waits a fixed time and the Coin Case read after is the check. New here:
    the fork plays no slots. *)

val spin_presses : Wire.command list
(** One spin: DOWN (bet 1), A (spin), A on each of the three reels, the payout
    waited out. *)

val to_seat : Grid_geometry.Direction.t list
(** From the clerk's spot (6, 4): east, south, south to the seat (7, 6). No one
    sits on the way (pret's players sit at (7, 8) and (4, 7)). *)

val seat_faces : Grid_geometry.Direction.t
(** West, at the machine. *)

val to_clerk : Grid_geometry.Direction.t list
(** Back from the seat: north, north, west to (6, 4). *)

val clerk_faces : Grid_geometry.Direction.t
(** North, at the clerk. *)

val play : log:(string -> unit) -> spins:int -> unit
(** From facing the coins clerk: {!to_seat}, a turn to the machine
    ([slots_walk_blocked] when a page shows), YES to "play?", [spins]
    {!spin_presses}, B and YES to quit, then {!to_clerk} facing the clerk. *)
