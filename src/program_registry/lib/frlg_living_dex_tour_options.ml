open Descriptor
module A = Frlg_actions.Living_dex_tour_args
module T = Frlg_actions.Living_dex_tour

let seconds key default doc : Run_options.declared =
  { key; value = One_of T.seconds_choices; presence = Default default; doc }

let options : Run_options.declared list =
  [
    {
      key = A.boxes_key;
      value = Text;
      presence = Default A.default_boxes;
      doc =
        "the boxes whose page is shown, in this order: boxes and ranges \
         (1-12,14), or none";
    };
    {
      key = A.per_slot_key;
      value = Text;
      presence = Default A.default_per_slot;
      doc =
        "the boxes then shown one Pokemon at a time, in this order \
         (5,6,7,8-10,4,2,1), or none; unown is every Unown letter, A to Z, ! \
         and ?; not Boxes 3, 13 and 14, which ACE uses";
    };
    seconds T.box_seconds_key T.default_box_seconds
      "how long each box's page stays up";
    seconds T.pokemon_seconds_key T.default_pokemon_seconds
      "how long each Pokemon's page stays up, from the press that asks for it; \
       reading the page can take longer than 1";
  ]

let program make =
  make ~id:"frlg.living_dex_tour" ~name:"Living Dex Tour"
    ~category:Dex_collection
    ~description:
      "Shows each PC box, then every living-dex Pokemon and Unown letter in \
       turn."
    ~dir:"living_dex_tour" ~backends:[ Mgba; Switch ] ?options:(Some options) ()
