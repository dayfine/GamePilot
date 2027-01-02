let max_rounds = 99999
let max_move_slot = 4
let max_cheer_turn = 99

let decls : Run_options.declared list =
  [
    {
      key = "rounds";
      value = Int_range (0, max_rounds);
      presence = Default "0";
      doc = "number of raid rounds to run (0 runs indefinitely)";
    };
    {
      key = "host_resets";
      value = One_of [ "true"; "false" ];
      presence = Default "true";
      doc = "true: host resets without saving after each battle to keep the den";
    };
    {
      key = "catch";
      value = One_of [ "true"; "false" ];
      presence = Optional;
      doc =
        "whether to catch on a win (defaults to true for joiners, false for \
         host when host_resets is true)";
    };
    {
      key = "ball";
      value = Text;
      presence = Default "poke";
      doc = "ball name used when catching the raid boss";
    };
    {
      key = "move_slot";
      value = Int_range (1, max_move_slot);
      presence = Default "1";
      doc = "1-based move slot to use on attacking turns (1 to 4)";
    };
    {
      key = "cheer_turn";
      value = Int_range (1, max_cheer_turn);
      presence = Optional;
      doc = "optional 1-based battle turn on which to cheer instead of attack";
    };
  ]
