open Descriptor

let max_batch = 30

let options : Run_options.declared list =
  [
    {
      key = "batch";
      value = Int_range (1, max_batch);
      presence = Default "10";
      doc = "moves per PC session before saving in-game (1-30)";
    };
    Frlg_actions.Census_ledger.census_declared;
  ]

let program make =
  make ~id:"frlg.living_dex" ~name:"Living Dex" ~category:Dex_collection
    ~description:
      "Organizes boxed shinies into Boxes 8-12 and extras into Boxes 1-2."
    ~dir:"living_dex" ~backends:[ Mgba; Switch ] ?options:(Some options) ()
