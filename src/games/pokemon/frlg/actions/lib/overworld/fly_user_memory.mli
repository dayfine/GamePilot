(** The member a run found knowing Fly ({!Fly_user.read}), kept for the run's
    later Flies and, in a series, its later checkpoints
    ([gamepilot run --from --to]), so a Fly does not page through every member's
    moves again. Fly's alone: Cut and Surf start from the overworld's prompt,
    where the game picks the member.

    What is remembered holds while the member keeps its slot and its moves. It
    is forgotten after an event that may change them: a battle the player fights
    (its EXP may teach a move in place of another), a swap, a trade, an item
    used, any game action not known to leave them alone ({!after_action}); a
    deposit forgets it only from the first slot that left. A run that loads a
    state, goes back to the save or fails forgets it; an RNG action's hard
    resets forget it when it was found since the last save. Kept: a member that
    joins (it comes after the last), and a switch in battle, which FireRed does
    not keep (pret pokefirered src/party_menu.c: the in-battle party menu puts
    gPlayerParty back in field order as it closes,
    [Task_ClosePartyMenuAndSetCB2]; the battle's order lives in
    gBattlePartyCurrentOrder alone).

    Where we differ from the fork's AutoStory
    (PokemonFRLG_AutoStoryFieldMoveUsers.cpp and
    PokemonFRLG_AutoStoryPartyRoster.cpp, on its AutoStory branch, not on fork
    main): it records a user for each field move, not Fly's alone; it tries the
    recorded slot first and checks that slot's party menu lists the move,
    scanning the others when it does not, so it forgets users only when the
    party's order changes (a deposit or withdrawal forgets all of them) or a
    load restores the copy the save kept; and it keeps them across program
    restarts in its settings. We fly with the remembered member without reading
    its menu first (and read the party again when that Fly fails), which is why
    this module forgets after any action that may change the party. *)

type t
(** The member remembered, if any, and whether the game has saved since it was
    found. *)

val create : unit -> t
(** Nothing remembered. *)

val find : t -> Fly_user.user option
(** The member remembered, if any. *)

val remember : t -> Fly_user.user -> unit
(** The member found, not in the save yet. *)

val saved : t -> unit
(** The game saved: the member remembered is in the save. *)

val back_to_save : log:(string -> unit) -> t -> unit
(** The game went back to its save: a member found since is forgotten. *)

val members_left : log:(string -> unit) -> t -> int list option -> unit
(** These slots (from 1) left the party: the members after the first of them
    moved up, so a member remembered there is forgotten; [None], slots not
    known: forgotten. *)

val forget : log:(string -> unit) -> why:string -> t -> unit
(** The member remembered, gone; a line names it and [why]
    (["after party_swap"]) when there was one. *)

val keeping_actions : string list
(** The game actions that move no member and change no moves: moving the player,
    the bag, the Start menu's reads, the overworld's field-move prompts, a
    member joining after the last, and a deposit, which tells {!members_left}
    itself. Names of {!Checkpoint_game}'s game actions (its test checks each).
*)

val catching_actions : string list
(** The catches: [capture], and the RNG ones, which hard-reset to the save. *)

val after_action : log:(string -> unit) -> t -> string -> passed:bool -> unit
(** After the game action of that name: a save ([save_game]) that passed saves;
    {!keeping_actions} keep the member; a catch ({!catching_actions}) that
    passed keeps it (nothing fainted to the player: GamePilot's catches use no
    attack that can knock out) and the RNG ones go {!back_to_save}; any other
    action, and a catch that failed, forgets it. *)
