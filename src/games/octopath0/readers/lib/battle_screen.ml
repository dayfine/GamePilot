type t = {
  cursor : Battle_cursor.t option;
  panel : Battle_panel.t option;
  ally : Party_place.t option;
  words : Battle_words.t;
}

let probes ~names ~picture =
  Battle_cursor.probes ~picture
  @ Battle_panel.probes ~picture
  @ Ally_target.probes ~picture
  @ Battle_words.probes ~names ~picture

let read ~party m =
  {
    cursor = Battle_cursor.read m;
    panel = Battle_panel.read m;
    ally = Ally_target.read m;
    words = Battle_words.read ~party m;
  }
