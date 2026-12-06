(** {!Pokemon_battle.Level_up}'s game steps for an Exp. Candy used from SV's Bag
    on one party member: what comes after the quantity is confirmed, until the
    Bag's list is back. Unlike a Rare Candy in FRLG, SV shows no stats window
    and one "<MON> grew to Lv. <L>!" for every level a stack gives, so no
    {!Pokemon_battle.Level_up.Stats} is ever reported.

    Read, in order (console A, 2026-12-05): the first message after the use is
    the member's ({!Pokemon_battle.Level_up.Exp}); messages are pressed through
    with A, one per message read finished. An evolution closes the Bag to the
    overworld first; the first message after that ("What? <MON> is evolving!")
    is the scene ({!Pokemon_battle.Level_up.Evolving}), let run with an A on
    that message and nothing else (B is never pressed). "Congratulations!" and
    the Pokédex entry are pressed through like any message, and a shelf
    animation with no message brings the Bag back on its pocket. A Yes/No over a
    message is a move to learn ({!Pokemon_battle.Level_up.Move_prompt}): it is
    not answered here, so the run stops and says to turn on Skip Move Learning
    in the Options. *)

type screen = {
  dialog : Sv_readers.Dialog_box.t;
  yes_no : Sv_readers.Yes_no.t;
  bag : Sv_readers.Bag_screen.t;
}
(** What the steps read. *)

val list_ready : screen -> bool
(** The Bag on Other Items with its list active: a row highlighted, no message,
    no submenu, quantity box or party column. *)

val look_ms : int
(** 30000: how long one look waits for something to answer, an evolution's scene
    with no message included. *)

val make :
  read_screen:(unit -> screen) ->
  submit:Sv_actions.Story_input.submit ->
  now:(unit -> float) ->
  log:(string -> unit) ->
  slot:int ->
  Pokemon_battle.Level_up.game_steps
(** The steps for one use on party slot [slot]; a new one per use. *)
