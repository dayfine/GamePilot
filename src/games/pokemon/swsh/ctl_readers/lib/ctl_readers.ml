(* The Sword and Shield readers [gamepilot ctl read swsh_NAME] runs once on the
   current frame: the screen readers of games/pokemon/swsh/readers (Battle_menu,
   Main_menu, Y_comm_icon, Area_banner, Dialog_box), each subscribed for one
   frame on the game picture and printed as [field: value] lines. Nothing here
   presses a button. *)

module R = Swsh_readers

type reader = Ctl_script.reader = {
  name : string;
  doc : string;
  read : picture:Wire.box -> (string * string) list;
}

let yes_no = function true -> "yes" | false -> "no"
let opt f = function Some v -> f v | None -> "none"

(* A reader made of fields, each a function of one frame read with [probes]
   subscribed; no frame from the daemon is a field of its own. *)
let fields probes table ~picture =
  Effects.with_probes (probes ~picture) (fun () ->
      match Effects.read () with
      | Some m -> List.map (fun (field, f) -> (field, f m)) table
      | None -> [ ("frame", "none from the daemon") ])

let flag f m = yes_no (f m)

(* The pills top to bottom, as Battle_menu numbers them. *)
let pill_names = [ "Fight"; "Pokemon"; "Bag"; "Run" ]

let pill i =
  Printf.sprintf "%d %s" i
    (Option.value ~default:"?" (List.nth_opt pill_names i))

let battle_menu =
  fields R.Battle_menu.probes
    [
      ("shown", flag R.Battle_menu.shown);
      ("selected", fun m -> opt pill (R.Battle_menu.selected_slot m));
    ]

let main_menu = fields R.Main_menu.probes [ ("open", flag R.Main_menu.shown) ]

let overworld =
  fields R.Y_comm_icon.probes [ ("y_comm_icon", flag R.Y_comm_icon.shown) ]

let area_banner =
  fields R.Area_banner.probes
    [
      ("shown", flag R.Area_banner.shown);
      ("area", fun m -> opt Fun.id (R.Area_banner.area m));
      ( "signature",
        fun m -> opt R.Area_banner.signature_to_string (R.Area_banner.read m) );
    ]

let dialog_name = function
  | R.Dialog_box.No_dialog -> "none"
  | R.Dialog_box.White_dialog -> "white"
  | R.Dialog_box.Black_dialog -> "black"

let dialog =
  fields R.Dialog_box.probes
    [ ("box", fun m -> dialog_name (R.Dialog_box.read m)) ]

let all =
  [
    {
      name = "battle_menu";
      doc = "the command pills shown, the selected one";
      read = battle_menu;
    };
    { name = "main_menu"; doc = "the X menu open"; read = main_menu };
    {
      name = "overworld";
      doc = "the Y-Comm icon (free control; hidden in Gym missions)";
      read = overworld;
    };
    {
      name = "area_banner";
      doc = "the area-name banner shown, its measured area, its signature";
      read = area_banner;
    };
    {
      name = "dialog";
      doc = "the bottom dialog box: white, black or none";
      read = dialog;
    };
  ]
