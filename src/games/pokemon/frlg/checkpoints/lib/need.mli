(** One thing a save must hold before a checkpoint's first event, for the
    pre-flight ({!Preflight}): a party member, a field move, a badge, money, a
    bag item, the place, or a plan's declared precondition. {!Plan_needs}
    collects them from a plan, {!Plan_preconditions} from its goal; this module
    says each in words. *)

type t =
  | Party_in_order of string list
      (** The party's members, these species in this order. *)
  | Party_includes of {
      members : string list;
      slots : Pokemon_engine.Postconditions.slot list;
    }  (** These species somewhere in the party, and these slots as given. *)
  | Member of { species : string; for_ : string }
      (** A member an event uses ([for_]: ["party_swap"]). *)
  | No_mail of { species : string; for_ : string }
      (** The first member of this species holds no Mail: a [pc_deposit] stores
          it, and the game will not store a Mail holder ("Please remove the
          MAIL."). *)
  | Holding_no_mail of { for_ : string }
      (** Some member holds no Mail: a [pc_deposit] stores the first such member
          (["member"]: ["holding_no_mail"]). *)
  | Knows_move of { move : string; for_ : string }
      (** Some member knows this field move: a [cut_tree] event's Cut, which the
          game lets any member that knows it use, or a [fly] event's Fly, which
          the first member that knows it uses. *)
  | Lead_move of { move : string; move_slot : int; for_ : string }
      (** The lead (party slot 1) knows [move] as its move [move_slot] (from 1):
          a Switch [wild_rng] catches a miss with the lead's Spore, move 1,
          unless its ["calibration_catch"] is ["throw_only"]
          ({!Frlg_actions.Wild_calibration_catch}). *)
  | Catcher of {
      species : string;
      min_level : int;
      moves : string list;
      for_ : string;
    }
      (** A member of this species at [min_level] or more that knows every one
          of [moves]: a [roamer_catch]'s catcher, which no checkpoint before the
          catch trains ([frlg.roamer_catcher] does). *)
  | Badge of { badge : string; for_ : string }
      (** The badge a field move needs outside battle (["fly"] needs
          ["thunder"]; [for_] is the action), read off the Trainer Card. The
          game checks the badge, not a count (pokefirered src/party_menu.c). *)
  | Money_at_least of { amount : int; for_ : string }
      (** At least this much money, for the event [for_] (a purchase). *)
  | Money_between of { min : int; max : int }
      (** Money in this range, both ends included. *)
  | Item_at_least of { item : string; count : int; for_ : string }
      (** At least [count] of the bag item, for the event [for_]. *)
  | Item_exactly of { item : string; count : int }
      (** Exactly [count] of the bag item. *)
  | Place of string  (** The checkpoint's start map. *)
  | Anywhere_start of Pokemon_engine.Pose.place_class
      (** The checkpoint starts anywhere in the class (outdoors). FireRed does
          not read the map: the pre-flight lets it pass, and the first Fly
          checks it (the game will not fly indoors). *)
  | Badges_at_least of int
      (** At least this many badges ({!Plan_preconditions}: [badges] a count).
      *)
  | Badges of string list  (** Each of these badges, by name. *)
  | Hall_of_fame  (** The Hall of Fame entered: a star on the card. *)
  | Caught_at_least of int
      (** At least this many species caught, the Trainer Card's Pokédex count
          ({!Plan_preconditions}: [caught]). *)
  | Free_party_slots of int
      (** At least this many of the party's 6 slots empty
          ({!Plan_preconditions}: [free_party_slots]): room for a catch. *)
  | Any_item of string list
      (** At least one of these bag items held, any one enough
          ({!Plan_preconditions}: [any_item]). *)

val describe : t -> string
(** The need as the pre-flight's NEED column ({!Preflight}) and the user guides
    (docs/guide/) say it: ["money at least ¥4100 (buy_coins)"]. *)

val asks_something : t -> bool
(** False for a need any save meets: money or an item at least 0, at least 0
    badges or species caught, an empty party order, badge list or [includes].
    The user guides leave these out (review rule R2,
    [.agents/rules/review-rules.md]). *)
