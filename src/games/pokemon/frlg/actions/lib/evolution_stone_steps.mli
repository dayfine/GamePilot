(** The game's {!Evolution_stone.game_steps}: the bag opened to the stone
    ({!Bag_items.open_to_item}), USE ({!Bag_items.use_selected}) and the party
    slot chosen as a Rare Candy's ({!Rare_candy_steps.choose_party_slot}), the
    screens after it read and answered by the party menu's level-up steps
    ({!Rare_candy_steps.party_menu_game_steps}: the evolution scene, any move
    prompt, the bag), and the bag closed through its fade
    ({!Menu_input.close_through_fades}). Run it with {!Menu_input.probes} and
    {!Rare_candy_steps.probes} subscribed. *)

val make : log:(string -> unit) -> Evolution_stone.game_steps
(** The steps, logging to [log]. *)
