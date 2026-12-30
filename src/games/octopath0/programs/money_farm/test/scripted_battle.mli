(** A battle played from a script: menus that answer presses as the game's do,
    between messages that come and go. *)

val party : Octopath0_money_farm.Farm_party.t
(** The party that fights. *)

(** What the game shows next. *)
type beat =
  | Turn of {
      actor : Octopath0_money_farm.Farm_party.role;
      row : int;  (** The acting row. *)
      opens_on : Octopath0_readers.Battle_cursor.t;
      fallen : Octopath0_readers.Party_place.t list;
      max_boost : bool;  (** Three R reach MAX. *)
    }  (** A member's turn, open until a move is confirmed. *)
  | Message of Octopath0_readers.Battle_words.message
      (** A message, shown on one frame. *)
  | Playing of Octopath0_readers.Party_place.t list
      (** An action plays, with these members down. *)
  | Spark
      (** For one frame a skill's sparks look like an open list with no name. *)
  | Nothing  (** No battle on the screen. *)

(** 自己的技能 or 學會的技能. *)
type skill_list = Own | Learned

(** A move that was confirmed. *)
type move =
  | Uses of {
      who : Octopath0_money_farm.Farm_party.role;
      list : skill_list;
      row : int;  (** Its row in the list. *)
      boost : int;  (** How often R was pressed, at most 3. *)
      on : Octopath0_readers.Party_place.t option;  (** The ally it is for. *)
    }  (** A skill. *)
  | Defends of Octopath0_money_farm.Farm_party.role
  | Escapes of Octopath0_money_farm.Farm_party.role
[@@deriving show]

val steps :
  beat list -> Octopath0_actions.Battle_turn.game_steps * (unit -> move list)
(** The steps over the script, and the moves confirmed so far. *)
