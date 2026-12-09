"""
Builds olist.duckdb from the raw CSVs by running the numbered SQL files in sql/.
Then exports the small tables the dashboard needs to data/processed/ as parquet.

    python scripts/build_db.py
"""
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
SQL_DIR = ROOT / "sql"
DB_PATH = ROOT / "olist.duckdb"
OUT_DIR = ROOT / "data" / "processed"

BUILD_STEPS = [
    "00_load_raw.sql",
    "02_staging.sql",
    "03_fct_orders.sql",
]


def run_file(con, name):
    print(f"running {name}")
    con.execute((SQL_DIR / name).read_text())


def main():
    if not (ROOT / "data" / "raw" / "olist_orders_dataset.csv").exists():
        raise SystemExit("raw data missing, run scripts/download_data.py first")

    con = duckdb.connect(str(DB_PATH))
    # relative paths inside the .sql files are from the repo root
    con.execute(f"set file_search_path = '{ROOT.as_posix()}'")

    run_file(con, BUILD_STEPS[0])

    print("\ndata quality checks on raw tables:")
    dq = con.execute((SQL_DIR / "01_data_quality_checks.sql").read_text()).df()
    print(dq.to_string(index=False))
    print()

    for step in BUILD_STEPS[1:]:
        run_file(con, step)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for table in ["fct_orders", "fct_order_items"]:
        out = OUT_DIR / f"{table}.parquet"
        con.execute(f"copy mart.{table} to '{out.as_posix()}' (format parquet, compression zstd)")
        n = con.execute(f"select count(*) from mart.{table}").fetchone()[0]
        print(f"exported mart.{table} ({n:,} rows) -> {out.relative_to(ROOT)}")

    con.close()


if __name__ == "__main__":
    main()
