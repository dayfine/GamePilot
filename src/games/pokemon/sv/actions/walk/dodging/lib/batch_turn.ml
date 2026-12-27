type t = {
  deg : float;
  want : float;
  since_ms : float;
  off_its_way : bool;
  asked_ms : float option;
}

let start =
  {
    deg = 0.;
    want = 0.;
    since_ms = Float.neg_infinity;
    off_its_way = false;
    asked_ms = None;
  }

let goes_out t = { t with want = t.deg }
let wants t want = { t with want }
let by t ~deg = { t with deg; want = deg; asked_ms = None }
let held_on t ~at_ms = { t with asked_ms = Some at_ms; since_ms = at_ms }

let turned t ~at_ms =
  let off_its_way = t.off_its_way || t.want <> 0. in
  held_on { (by t ~deg:t.want) with off_its_way } ~at_ms

let as_it_ran t ~at_ms = { (by t ~deg:t.deg) with asked_ms = Some at_ms }

let onto_way t ~deg ~off_its_way ~at_ms ~turn_due =
  {
    deg;
    want = deg;
    since_ms = (if turn_due then at_ms else t.since_ms);
    off_its_way;
    asked_ms = Some at_ms;
  }

let calm t = { (by t ~deg:0.) with off_its_way = false }
let fought t ~now = { (calm t) with since_ms = now }
