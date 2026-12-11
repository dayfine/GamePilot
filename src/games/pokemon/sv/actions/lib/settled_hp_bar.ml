(* A card's HP bar, its lit share, at the latest frame. *)
let hp_fraction fraction () = Option.bind (Battle_press.read_frame ()) fraction

(* The HP bar slides in with the action menu's card: a menu's first frames
   light part of it (0.02 read for 0.59), which fed the heal guards heals of 0
   or less. The share is taken once [settle_reads] fresh frames in a row light
   some of the bar (a lead at an action menu has HP) and agree within
   [settle_tolerance]; not within [max_settle_frames] frames, or the bar not
   probed, it is unread. *)
let settle_reads = 3
let settle_tolerance = 0.02
let max_settle_frames = 15

let spread reads =
  List.fold_left Float.max 0. reads -. List.fold_left Float.min 1. reads

let push share reads =
  share :: List.filteri (fun i _ -> i < settle_reads - 1) reads

let settled reads =
  List.length reads = settle_reads && spread reads <= settle_tolerance

let read_with fraction =
  let rec settle frames reads =
    match hp_fraction fraction () with
    | None -> None
    | Some share ->
        let reads = if share > 0. then push share reads else [] in
        if settled reads then Some share
        else if frames + 1 >= max_settle_frames then None
        else settle (frames + 1) reads
  in
  settle 0 []

let read () = read_with Sv_readers.Battle_hp.fraction
let read_partner () = read_with Sv_readers.Battle_hp.partner_fraction
