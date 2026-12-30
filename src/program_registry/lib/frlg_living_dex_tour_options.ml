open Descriptor
module T = Frlg_actions.Living_dex_tour

let options : Run_options.declared list =
  [
    {
      key = "show";
      value = One_of T.choices;
      presence = Default T.default_choice;
      doc =
        "what to show: pages is each of the 14 boxes' pages, kanto is #1 to \
         #150 one by one, later is the species past #151, unown is each \
         letter, all is the four in that order";
    };
    {
      key = "seconds";
      value = Int_range (1, T.max_seconds);
      presence = Default (string_of_int T.default_seconds);
      doc = "how long each Pokemon's page stays up";
    };
  ]

let program make =
  make ~id:"frlg.living_dex_tour" ~name:"Living Dex Tour"
    ~category:Dex_collection
    ~description:
      "Shows each PC box, then every living-dex Pokemon and Unown letter in \
       turn."
    ~dir:"living_dex_tour" ~backends:[ Mgba; Switch ] ?options:(Some options) ()
