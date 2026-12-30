open Descriptor
module T = Frlg_actions.Living_dex_tour

let options : Run_options.declared list =
  [
    {
      key = "boxes";
      value = One_of T.choices;
      presence = Default T.default_choice;
      doc =
        "which living-dex boxes to show: kanto is Boxes 8-12 (#1 to #150), \
         later is Boxes 5-7 (the species past #151), all is both";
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
    ~description:"Shows every living-dex Pokemon's summary page in turn."
    ~dir:"dex/living_dex_tour" ~backends:[ Mgba; Switch ]
    ?options:(Some options) ()
