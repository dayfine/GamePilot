open Octopath0_readers

let character name : Character.t = { name; pictures = name }
let healer = character "healer"
let reviver = character "reviver"
let fighter row = character (Printf.sprintf "fighter %d" row)
let reserve row = character (Printf.sprintf "reserve %d" row)

let member_at ({ row; side } : Party_place.t) =
  match (row, side) with
  | 0, Front -> healer
  | 0, Back -> reviver
  | _, Front -> fighter (row + 1)
  | _, Back -> reserve (row + 1)

let setup : Octopath0_actions.Party_setup.t =
  {
    homes = List.map (fun at -> (member_at at, at)) Party_place.all;
    healer;
    reviver;
  }
