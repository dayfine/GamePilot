open Descriptor
module A = Frlg_actions.Release_box_args

let options : Run_options.declared list =
  [
    {
      key = "box";
      value = One_of (List.map string_of_int A.boxes);
      presence = Default (string_of_int A.default_box);
      doc =
        "the PC box to empty: 4 is where catches arrive, 1 and 2 hold extras";
    };
  ]

let program make =
  make ~id:"frlg.release_box" ~name:"Release Box" ~category:Dex_collection
    ~description:"Releases every throwaway Pokemon in one PC box."
    ~dir:"release_box" ~backends:[ Mgba; Switch ] ?options:(Some options) ()
