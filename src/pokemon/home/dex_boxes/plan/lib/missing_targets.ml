type missing = { target : Dex_layout.target; occupant : Home_box.observation }

let check observed (target : Dex_layout.target) =
  match Home_box.observe observed target.place with
  | Unknown ->
      Error
        ("missing audit requires a reading of "
        ^ Home_box.show_place target.place)
  | Occupied pokemon when Dex_layout.fits target pokemon -> Ok None
  | occupant -> Ok (Some { target; occupant })

let rec check_all observed found = function
  | [] -> Ok (List.rev found)
  | target :: rest -> (
      match check observed target with
      | Error e -> Error e
      | Ok None -> check_all observed found rest
      | Ok (Some missing) -> check_all observed (missing :: found) rest)

let find observed (selection : Dex_layout.selection) =
  let by_national (a : Dex_layout.target) (b : Dex_layout.target) =
    Int.compare a.national b.national
  in
  check_all observed [] (List.stable_sort by_national selection.targets)
