import csv
from pathlib import Path


def read_annotations(path):
    annotations = {}
    attempt_id = 0
    pattern_type = None
    with path.open(encoding="utf-8-sig", newline="") as source:
        for line in source:
            line = line.strip()
            if line.startswith("BEGIN LAUNDERING ATTEMPT - "):
                attempt_id += 1
                pattern_type = line.removeprefix("BEGIN LAUNDERING ATTEMPT - ").split(":", 1)[0]
            elif line.startswith("END LAUNDERING ATTEMPT - "):
                pattern_type = None
            elif line:
                fields = tuple(next(csv.reader([line])))
                if pattern_type is None or len(fields) != 11 or fields[-1] != "1":
                    raise ValueError(f"Invalid pattern row: {line}")
                key = fields[:-1]
                if key in annotations:
                    raise ValueError(f"Invalid or repeated pattern row: {line}")
                annotations[key] = (pattern_type, attempt_id)
    return annotations


def main():
    annotations = read_annotations(Path("HI-Small_Patterns.txt"))
    matched = set()
    with (
        Path("HI-Small_Trans.csv").open(encoding="utf-8-sig", newline="") as source,
        Path("transactions.csv").open("w", encoding="utf-8", newline="") as target,
    ):
        rows = csv.reader(source)
        output = csv.writer(target, lineterminator="\n")
        output.writerow([*next(rows), "pattern_type", "pattern_attempt_id"])
        for row in rows:
            key = tuple(row[:-1])
            annotation = annotations.get(key)
            if annotation is not None:
                if key in matched:
                    raise ValueError(f"Pattern row matches multiple transactions: {row}")
                matched.add(key)
                row[-1] = "1"
            output.writerow([*row, *(annotation or ("", ""))])
    if len(matched) != len(annotations):
        raise ValueError(f"{len(annotations) - len(matched)} pattern rows have no matching transaction")


if __name__ == "__main__":
    main()
