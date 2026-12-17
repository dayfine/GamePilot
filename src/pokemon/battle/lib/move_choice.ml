type effectiveness =
  | No_effect
  | Not_very_effective
  | Unknown
  | Effective
  | Super_effective

let rank_no_effect = 0
let rank_not_very_effective = 1
let rank_unknown = 2
let rank_effective = 3
let rank_super_effective = 4

let rank = function
  | No_effect -> rank_no_effect
  | Not_very_effective -> rank_not_very_effective
  | Unknown -> rank_unknown
  | Effective -> rank_effective
  | Super_effective -> rank_super_effective

let effectiveness_name = function
  | No_effect -> "no effect"
  | Not_very_effective -> "not very effective"
  | Unknown -> "unknown"
  | Effective -> "effective"
  | Super_effective -> "super effective"

let of_option = function None -> Unknown | Some e -> e

let order ?(excluded = []) ?(available = fun _ -> true) ~effectiveness slots =
  let eligible slot = (not (List.mem slot excluded)) && available slot in
  slots |> List.filter eligible
  |> List.map (fun slot -> (slot, rank (effectiveness slot)))
  |> List.stable_sort (fun (_, ra) (_, rb) -> Int.compare rb ra)
  |> List.map fst

let choose ?excluded ?available ~effectiveness slots =
  match order ?excluded ?available ~effectiveness slots with
  | slot :: _ -> Some slot
  | [] -> None
