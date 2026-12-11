let row_step = 80
let strip : Switch.Native_box.t = { x = 1708; y = 622; w = 20; h = 30 }
let ids = [ "sv.move_learn_forget"; "sv.move_learn_keep" ]

let probes ~picture =
  List.mapi
    (fun i id ->
      Switch.Box_color.probe ~picture ~id
        { strip with y = strip.y + (i * row_step) })
    ids
  |> List.concat

type t = On_forget | On_keep | Not_shown

let read m =
  let stats = List.filter_map (Switch.Solid_color.stats m) ids in
  if List.length stats <> List.length ids then Not_shown
  else
    match Menu_colors.lit_among ~dark:Menu_colors.light_grey stats with
    | Some 0 -> On_forget
    | Some _ -> On_keep
    | None -> Not_shown
