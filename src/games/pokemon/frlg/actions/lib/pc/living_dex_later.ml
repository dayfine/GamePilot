let first_box = 5
let box_count = 3
let slots_per_box = Pc_box_walk.box_slots
let boxes = List.init box_count (fun i -> first_box + i)

(* The species past #151 a FireRed or LeafGreen save can hold, in national
   order: each line's species and its "also" stages in shiny_living_dex.json
   (FireRed, LeafGreen and both), 65 in all. A species the save can't have yet
   keeps its slot, so later arrivals never shift the rest. *)
let species =
  [
    "sentret";
    "furret";
    "ledyba";
    "ledian";
    "spinarak";
    "ariados";
    "crobat";
    "pichu";
    "cleffa";
    "igglybuff";
    "togepi";
    "togetic";
    "natu";
    "xatu";
    "bellossom";
    "marill";
    "azumarill";
    "politoed";
    "hoppip";
    "skiploom";
    "jumpluff";
    "yanma";
    "wooper";
    "quagsire";
    "murkrow";
    "slowking";
    "misdreavus";
    "unown";
    "wobbuffet";
    "dunsparce";
    "steelix";
    "qwilfish";
    "scizor";
    "heracross";
    "sneasel";
    "slugma";
    "magcargo";
    "swinub";
    "piloswine";
    "remoraid";
    "octillery";
    "delibird";
    "mantine";
    "skarmory";
    "kingdra";
    "phanpy";
    "donphan";
    "porygon2";
    "tyrogue";
    "hitmontop";
    "smoochum";
    "elekid";
    "magby";
    "blissey";
    "raikou";
    "entei";
    "suicune";
    "larvitar";
    "pupitar";
    "tyranitar";
    "lugia";
    "ho-oh";
    "azurill";
    "wynaut";
    "deoxys";
  ]

let slot wanted =
  let rec find i = function
    | [] -> None
    | s :: _ when s = wanted -> Some i
    | _ :: rest -> find (i + 1) rest
  in
  Option.map
    (fun i -> (first_box + (i / slots_per_box), i mod slots_per_box))
    (find 0 species)
