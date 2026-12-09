"""
Runs every query in sql/analysis/ against olist.duckdb and saves the result
to outputs/<query name>.csv. Prints a preview of each one.

    python scripts/run_analysis.py            # all of them
    python scripts/run_analysis.py 06         # just the files starting with 06
"""
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
QUERY_DIR = ROOT / "sql" / "analysis"
OUT_DIR = ROOT / "outputs"


def main():
    prefix = sys.argv[1] if len(sys.argv) > 1 else ""
    con = duckdb.connect(str(ROOT / "olist.duckdb"), read_only=True)
    OUT_DIR.mkdir(exist_ok=True)

    for path in sorted(QUERY_DIR.glob(f"{prefix}*.sql")):
        df = con.execute(path.read_text()).df()
        df.to_csv(OUT_DIR / f"{path.stem}.csv", index=False)
        print(f"\n=== {path.stem}  ({len(df)} rows)")
        print(df.head(25).to_string(index=False))

    con.close()


if __name__ == "__main__":
    main()
