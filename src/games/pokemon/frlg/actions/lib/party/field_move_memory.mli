(** The party members a run found using a field move from the party menu, kept
    for the run's later events and, in a series, its later checkpoints
    ([gamepilot run --from --to]), so a Fly does not page through every member's
    moves again ({!Fly_user.read}). Only Fly's user is read today: Cut and Surf
    start from the overworld's prompt, where the game picks the member.

    What is remembered holds while the member keeps its slot and its moves. It
    is forgotten after an event that may change them: a battle the player fights
    (its EXP may teach or forget a move), a swap, a trade, an item used, any
    action not known to leave them alone ({!after_action}); a deposit forgets
    only the members from the first slot that left. A run that loads a state,
    goes back to the save or fails forgets it all; an RNG action's hard resets
    forget only what was found since the last save. Kept: a member that joins
    (it comes after the last), and a switch in battle, which FireRed does not
    keep (pret pokefirered src/party_menu.c: the in-battle party menu puts
    gPlayerParty back in field order as it closes,
    [Task_ClosePartyMenuAndSetCB2]; the battle's order lives in
    gBattlePartyCurrentOrder alone). GamePilot's own: the fork's AutoStory reads
    no Fly user. *)

type t
(** Each field move's member, at most one per move, and whether the game has
    saved since it was found. *)

val create : unit -> t
(** Nothing remembered. *)

val find : t -> string -> Fly_user.user option
(** The member remembered for this field move (["fly"]), if any. *)

val remember : t -> string -> Fly_user.user -> unit
(** The member found for this field move, not in the save yet. *)

val saved : t -> unit
(** The game saved: everything remembered is in the save. *)

val back_to_save : log:(string -> unit) -> t -> unit
(** The game went back to its save: what was found since is forgotten. *)

val members_left : log:(string -> unit) -> t -> int list option -> unit
(** These slots (from 1) left the party: the members after the first of them
    moved up, so a member remembered there is forgotten; [None], slots not
    known: everything. *)

val forget : log:(string -> unit) -> why:string -> t -> unit
(** Every member remembered, gone; a line names them and [why]
    (["after party_swap"]) when there were any. *)

val after_action : log:(string -> unit) -> t -> string -> passed:bool -> unit
(** After the game action of that name, as above: a save ([save_game]) saves;
    the actions known to move no member keep it (a Fly, the mart, a PC
    withdrawal, a deposit, which tells {!members_left} itself); a catch
    ([capture], [wild_rng], [gift_rng], [static_rng]) keeps it when it passed
    (nothing fainted to the player: GamePilot's catches use no attack that can
    knock out) and the RNG ones go {!back_to_save}; any other action, and a
    catch that failed, forgets it. *)
