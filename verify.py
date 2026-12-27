"""Offline consistency checks for the published measurements. Python 3.11+."""
import csv
import gzip
import json
from pathlib import Path

if not __debug__:
    raise RuntimeError("Run without -O so consistency checks are enabled")

root = Path(__file__).parent / "results"
check = root / "check"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def metrics(folder, variant, point):
    data = read(folder / f"{variant}-{point}.json")
    assert data["name"] == "http.server.requests"
    return {entry["statistic"]: entry["value"] for entry in data["measurements"]}


for folder in [root, check, root / 'async']:
    with (folder / "jmeter.csv").open() as fp:
        table = list(csv.DictReader(fp))
    assert len(table) == 4
    for v in ("before", "after"):
        elapsed = {"answer": [], "parse": []}
        first, last = float("inf"), 0
        with gzip.open(folder / f"{v}.jtl.gz", "rt") as fp:
            for row in csv.DictReader(fp):
                assert row["success"] == "true"
                name = row["label"]
                assert row["responseCode"] == {"answer": "200", "parse": "202"}[name]
                ms, start = int(row["elapsed"]), int(row["timeStamp"])
                elapsed[name].append(ms)
                first, last = min(first, start), max(last, start + ms)
        for name, times in elapsed.items():
            line = next(r for r in table if r["variant"] == v and r["endpoint"] == name)
            times.sort()
            n = len(times)
            assert int(line["n"]) == n and int(line["errors"]) == 0
            assert float(line["rps"]) == round(n * 1000 / (last - first), 2)
            assert float(line["mean_ms"]) == round(sum(times) / n, 3)
            for key, q in [("median_ms", 50), ("p95_ms", 95), ("p99_ms", 99), ("max_ms", 100)]:
                assert int(line[key]) == times[(q * n - 1) // 100]
        if folder != root:
            delta = metrics(folder, v, "end")["COUNT"] - metrics(folder, v, "start")["COUNT"]
            assert delta == len(elapsed["answer"])
        print(folder.name, v, "JMeter OK", len(elapsed["answer"]), len(elapsed["parse"]))

for file, threads in [("jmh.json", 1), ("jmh-4.json", 4)]:
    data = read(root / file)
    assert len(data) == 3
    for method in data:
        assert method["threads"] == threads
        assert [len(f) for f in method["primaryMetric"]["rawData"]] == [5, 5]
    print(file, "OK")

spans = {s["spanID"]: s for s in read(check / "distributed.json")}
logs = read(check / "collector.json")
assert {s["service"] for s in spans.values()} == {"catalog", "review-parser"}
assert len(logs) == len({x["spanId"] for x in logs}) == 6
for event in logs:
    span = spans[event["spanId"]]
    assert event["traceId"] == span["traceID"]
    assert event["stage"] == span["operationName"]
    assert event["time"] and not event["time"].startswith("1970")
    assert 0 < event["logUs"] <= span["duration"]
assert read(check / "job.json")["savedReviews"] == 3
print("OpenTelemetry + Jaeger OK")
