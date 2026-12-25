module W = Frlg_readers.Pc_box_screen

type t = No_box_screen | Shows of W.wallpaper option | Stars

(* With the hand on the title, the PKMN DATA panel shows no Pokémon, so
   Pc_screen.box_screen_shown reads. *)
let title_bar m =
  if not (Frlg_readers.Pc_screen.box_screen_shown m) then None
  else if Frlg_readers.Box_wallpaper.stars m = Some true then Some Stars
  else Some (Shows (W.title_wallpaper m))

let read () =
  Effects.with_probes
    (Frlg_readers.Box_wallpaper.border_probe :: Frlg_readers.Pc_screen.probes)
    (fun () ->
      Option.value ~default:No_box_screen (Ace_trigger.box_reading title_bar))
