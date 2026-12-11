(** SV's item use from a battle's Bag, read by {!Sv_readers.Battle_bag}.
    GamePilot's own: the fork's SV battles never use an item. The row is the
    plan's, or the one whose icon is the item of a kind the plan asks for. *)

val use_item :
  ?check_target:bool ->
  log:(string -> unit) ->
  unit Pokemon_battle.Battle.item ->
  bool
(** Uses [item]'s Medicine row on its [on_slot] (default the lead); [true] once
    the Bag closes for the turn, with [check_target] only once the party
    column's cursor reads on [on_slot]. Anything else backs out to the action
    menu and gives [false]. *)

val use_kind :
  ?check_target:bool ->
  log:(string -> unit) ->
  picture:Wire.box ->
  icons:Sv_readers.Battle_bag_icons.t ->
  on_slot:int option ->
  Heal_policy.Heal_rule.item_kind ->
  bool
(** Opens the Bag, reads its rows' items by their icons over a few frames
    ({!Sv_readers.Battle_bag_icons}), and uses the kind's best item
    ({!Heal_item_choice}) as {!use_item} uses a row. No such item read: backs
    out to the action menu and gives [false]. *)
