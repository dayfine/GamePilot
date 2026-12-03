(** A battle written down as data: the commands for the first action menus in
    order, what to do at the action menus after them, whom to send in when a
    member faints, and the answers to the prompts. {!Scripted_battle} plays it
    on a {!Battle.game_steps}.

    One command per action menu: a single battle asks once a turn, a double
    battle twice (its left battler first). The Mail Glitch's three battles:

    - switch-grind (mg-04): [opening = [Switch 1]], [fallback = Attack] with the
      sweeper's moves, [send_ins = [{ slot = 1; then_ = None }]] in case the
      trainee faints before the switch, [switch_refused = Some Flee] for a
      sweeper that fainted in an earlier battle, [level_up] learning [move] into
      [slot]; a second faint, the sweeper's, finds no send-in left and fails the
      battle;
    - the Leppa Berry's PP drain (mg-05a, [Frlg_actions.Berry_pp]):
      [fallback = Attack] with the move, then the backup once it is refused;
    - the double battle (mg-05, [Frlg_actions.Mail_glitch_battle]): the whole
      battle as the opening (the Berry turn, Knock Off on the ally, a switch, a
      switch, Recycle, then Surf and Recycle in turn), [fallback = Stop].

    (Faint-and-flee, the old Route 8 plan's Berry holder, is the same shape with
    [send_ins = [{ slot = 1; then_ = Some Flee }]].) *)

(** One action-menu command in a battle script's opening. *)
type 'pocket command =
  | Move of {
      slot : int;  (** move slot from 0 *)
      target : Battle.target;  (** move target *)
      name : string option;
          (** the move the slot must hold, checked where the game steps can read
              it *)
    }  (** use the move in [slot] *)
  | Switch of int  (** party slot *)
  | Item of 'pocket Battle.item  (** use a bag item *)
  | Run  (** attempt to flee *)

type backup = {
  slot : int;
      (** The party slot switched in, as the party list in battle shows it at
          the battle's start (from 0). A switch swaps the member out (slot 0)
          and the one in (pokefirered party_menu.c, SwitchPartyOrder), so the
          slots of the backups after it still hold. *)
  move_slots : int list;  (** its attack slots, used as [Attack]'s [slots] *)
}
(** A member switched in to attack once the one out has no attack slot left (a
    single battle). *)

(** What each action menu after the opening gets. *)
type fallback =
  | Attack of {
      slots : int list;
          (** the first of these the game has not refused in this battle (no PP
              left), so a list rotates as each runs dry *)
      target : Battle.target;  (** target for the chosen move *)
      backups : backup list;
          (** once every one of [slots] is refused (or [slots] is [[]]): the
              first backup is switched in and attacks with its own slots, the
              rest its backups; a backup whose switch is refused (fainted) is
              passed over. [[]]: every slot refused fails the battle. *)
    }
      (** attack with the first unrefused move slot, falling back to [backups]
          when every slot is refused *)
  | Flee  (** RUN, again after a failed escape *)
  | Stop  (** nothing: an action menu after the opening fails the battle *)

type send_in = {
  slot : int;  (** the party slot sent in *)
  then_ : fallback option;  (** the fallback from then on; [None] keeps it *)
}
(** The answer to one forced switch-in, in the order they come. A switch-in also
    drops what is left of the opening: it was written for the battle as it
    started, and the member it planned for has fallen. *)

type 'pocket heal = {
  item : 'pocket Battle.item;  (** the healing item to use from the bag *)
  max_uses : int;  (** maximum reactive heals in one battle *)
}
(** Reactive in-battle healing before taking the next command or fallback. *)

type 'pocket t = {
  opening : 'pocket command list;  (** commands played on the first menus *)
  fallback : fallback;  (** what runs on every action menu after [opening] *)
  send_ins : send_in list;
      (** A switch-in past these fails the battle: a member fell that the script
          did not plan for. *)
  switch_refused : fallback option;
      (** The fallback from a refused [Switch] on ("... has no energy left to
          battle!": the member fainted in an earlier battle), the rest of the
          opening dropped; [None] fails the battle. *)
  level_up : Level_up_policy.t;
      (** How level-ups, move learns and evolutions in this battle are answered
          ({!Level_up}). *)
  use_next : bool;  (** "Use next POKéMON?" *)
  heal : 'pocket heal option;
      (** Reactive healing checked at each action menu when
          {!Battle.game_steps.active_hp_low} is true, up to [max_uses] times. *)
  max_menus : int;  (** more action menus than this fail the battle *)
  event_timeout_ms : int;  (** the longest wait for the battle's next event *)
}
(** A complete battle script played by {!Scripted_battle}. *)

val default_max_menus : int
(** 40: well past any Mail Glitch battle (the fork's loops allow 12 to 25
    turns), short of a battle that has gone wrong (a RUN refused for ever). *)

val default_event_timeout_ms : int
(** 60 s, the fork's BATTLE_MENU_TIMEOUT: the longest a turn's text and
    animations take. *)

val make :
  ?opening:'pocket command list ->
  ?send_ins:send_in list ->
  ?switch_refused:fallback ->
  ?level_up:Level_up_policy.t ->
  ?use_next:bool ->
  ?heal:'pocket heal ->
  ?max_menus:int ->
  ?event_timeout_ms:int ->
  fallback ->
  'pocket t
(** No opening, no send-ins, a refused switch failing, all level-up moves and
    evolutions declined ({!Level_up_policy.decline_all}), NO to "Use next
    POKéMON?", no reactive healing, and the defaults above. *)

val describe_command : 'pocket command -> string
(** ["move 2 (ally)"], ["switch to 3"], ["item row 0"], ["run"]. *)
