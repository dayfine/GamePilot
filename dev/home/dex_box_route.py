"""Order HOME transfers through a single empty 6-by-5 game box."""

from collections import defaultdict


COLUMNS = 6
STAGING_CAPACITY = 30
HOME_FIRST = (0, 0)
# Calibrated against the unsaved ten-move trial.
CURSOR_SECONDS = 0.36
PICK_OR_DROP_SECONDS = 0.50
BOX_VISIT_SECONDS = (8, 14)


def position(slot, *, game=False):
    row, column = divmod(slot - 1, COLUMNS)
    return row, column + (COLUMNS if game else 0)


def distance(first, second):
    return abs(first[0] - second[0]) + abs(first[1] - second[1])


def stage_slots(moves, *, optimized):
    free = set(range(1, STAGING_CAPACITY + 1))
    result = []
    for move in moves:
        source = move["source"]["slot"]
        destination = move["destination"]["slot"]
        if optimized:
            def stage_cost(slot):
                stage = position(slot, game=True)
                return (
                    distance(position(source), stage) + distance(stage, position(destination)),
                    slot,
                )
            slot = min(free, key=stage_cost)
        else:
            slot = source if source in free else min(free)
        free.remove(slot)
        result.append({**move, "staging_slot": slot})
    return result


def visits(moves, endpoint, *, optimized):
    by_box = defaultdict(list)
    for move in moves:
        by_box[move[endpoint]["box"]].append(move)

    def positions(move):
        home = position(move[endpoint]["slot"])
        game = position(move["staging_slot"], game=True)
        return (home, game) if endpoint == "source" else (game, home)

    route = []
    for box, pending in sorted(by_box.items()):
        cursor = HOME_FIRST
        steps = 0
        ordered = []
        while pending:
            if optimized:
                def next_cost(move):
                    pickup, drop = positions(move)
                    return distance(cursor, pickup) + distance(pickup, drop)
                move = min(pending, key=next_cost)
                pending.remove(move)
            else:
                move = pending.pop(0)
            pickup, drop = positions(move)
            steps += distance(cursor, pickup) + distance(pickup, drop)
            cursor = drop
            ordered.append(move["national_dex"])
        route.append({
            "box": box,
            "national_dex_order": ordered,
            "cursor_inputs": steps + distance(cursor, HOME_FIRST),
        })
    return route


def batch_route(moves, *, optimized):
    staged = stage_slots(moves, optimized=optimized)
    pickup = visits(staged, "source", optimized=optimized)
    drop = visits(staged, "destination", optimized=optimized)
    return {
        "staged": [
            {"national_dex": move["national_dex"], "staging_slot": move["staging_slot"]}
            for move in staged
        ],
        "pickup": pickup,
        "drop": drop,
        "cursor_inputs": sum(visit["cursor_inputs"] for visit in (*pickup, *drop)),
    }


def route_batches(ordered, size, *, optimized):
    batches = []
    for offset in range(0, len(ordered), size):
        group = ordered[offset:offset + size]
        baseline = batch_route(group, optimized=False)
        if optimized:
            alternate = batch_route(group, optimized=True)
            baseline = min((baseline, alternate), key=lambda b: b["cursor_inputs"])
        batches.append(baseline)
    return batches


def counts(batches):
    return (
        sum(batch["cursor_inputs"] for batch in batches),
        sum(len(batch["pickup"]) + len(batch["drop"]) for batch in batches),
    )


def route(moves):
    """Compare source-first and destination-first grouping at several batch sizes."""
    by_source = sorted(moves, key=lambda move: move["source"]["box"])
    by_destination = sorted(moves, key=lambda move: move["destination"]["box"])
    baseline = route_batches(by_source, STAGING_CAPACITY, optimized=False)

    def route_seconds(batches):
        inputs, visits = counts(batches)
        return inputs * CURSOR_SECONDS + visits * sum(BOX_VISIT_SECONDS) / 2

    candidates = (
        route_batches(ordered, size, optimized=True)
        for ordered in (by_source, by_destination)
        for size in (15, 20, 25, STAGING_CAPACITY)
    )
    batches = min(candidates, key=route_seconds, default=baseline)
    baseline_inputs, baseline_visits = counts(baseline)
    cursor_inputs, box_visits = counts(batches)
    pick_and_drop = 4 * len(moves)
    handling_seconds = cursor_inputs * CURSOR_SECONDS + pick_and_drop * PICK_OR_DROP_SECONDS
    return {
        "batches": batches,
        "baseline_cursor_inputs": baseline_inputs,
        "baseline_box_visits": baseline_visits,
        "cursor_inputs": cursor_inputs,
        "pickup_and_drop_inputs": pick_and_drop,
        "box_visits": box_visits,
        "handling_seconds": round(handling_seconds, 1),
        "estimated_move_seconds": [
            round(handling_seconds + box_visits * seconds, 1)
            for seconds in BOX_VISIT_SECONDS
        ],
    }
