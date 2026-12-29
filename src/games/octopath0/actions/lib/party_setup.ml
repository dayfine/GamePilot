open Octopath0_readers

type t = {
  homes : (Character.t * Party_place.t) list;
  healer : Character.t;
  reviver : Character.t;
}

let home setup who = List.assoc_opt who setup.homes
