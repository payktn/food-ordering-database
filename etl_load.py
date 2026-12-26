"""
ETL loading script: Kaggle CSV files  ->  MySQL 8.4 database

File   : etl_load.py
Needs  : Python 3.10+, pandas, SQLAlchemy, PyMySQL  (pip install -r requirements.txt)

What it does (fully automated, one command):
  E  Extract   - read the ORIGINAL Kaggle CSV files (unchanged download)
  T  Transform - clean and reshape them to match our relational schema
  L  Load      - create the schema (DDL), load the Kaggle tables in
                 foreign-key order, run the DML script for our custom
                 tables, then verify the result.

Usage (Windows example):
  python etl_load.py --user root --password YOUR_PASSWORD
  python etl_load.py --user root --password YOUR_PASSWORD --database food_ordering_test --reset

Options:
  --host / --port / --user / --password   MySQL connection (password can also
                                          come from the MYSQL_PASSWORD
                                          environment variable or a .env file)
  --database   target database name (default food_ordering)
  --data-dir   folder with the original Kaggle CSV files (default Kaggle_Data)
  --ddl / --dml   SQL scripts to run (default: the two files next to this script)
  --reset      drop the target database first if it already exists
"""

import argparse
import logging
import os
import re
import sys
import time
from pathlib import Path

import pandas as pd
from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL

HERE = Path(__file__).resolve().parent
DEFAULT_DB = "food_ordering"

log = logging.getLogger("etl")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def load_dotenv(path: Path) -> None:
    """Very small .env reader (KEY=VALUE lines) so no extra package is needed."""
    if not path.exists():
        return
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            key, value = line.split("=", 1)
            os.environ.setdefault(key.strip(), value.strip().strip('"').strip("'"))


def split_sql_script(sql: str) -> list[str]:
    """Split a .sql file into single statements.

    Understands the MySQL client 'DELIMITER' command (used around the
    triggers in the DDL file) and ignores '--' comment lines.
    """
    statements, buffer, delimiter = [], [], ";"
    for raw_line in sql.splitlines():
        line = raw_line.strip()
        if not buffer and (line == "" or line.startswith("--")):
            continue
        match = re.match(r"(?i)^DELIMITER\s+(\S+)\s*$", line)
        if match:
            delimiter = match.group(1)
            continue
        buffer.append(raw_line)
        # ignore a trailing "-- comment" when looking for the delimiter
        check = re.sub(r"\s+--\s[^']*$", "", line)
        if check.endswith(delimiter):
            buffer[-1] = buffer[-1][: buffer[-1].rfind(delimiter)]
            stmt = "\n".join(buffer).strip()
            if stmt:
                statements.append(stmt)
            buffer = []
    tail = "\n".join(buffer).strip()
    if tail:
        statements.append(tail)
    return statements


def run_sql_file(conn, path: Path, database: str, skip_db_statements: bool) -> int:
    """Run every statement in a .sql file. Returns the number of statements."""
    statements = split_sql_script(path.read_text(encoding="utf-8"))
    count = 0
    for stmt in statements:
        first = stmt.lstrip().upper()
        # The DDL file creates 'food_ordering' itself. When the user
        # asked for a different database name we skip those 3 lines and
        # use the database this script already created.
        if skip_db_statements and (
            first.startswith("DROP DATABASE")
            or first.startswith("CREATE DATABASE")
            or first.startswith("USE ")
        ):
            continue
        conn.exec_driver_sql(stmt.replace("%", "%%"))
        count += 1
    log.info("  ran %d statements from %s", count, path.name)
    return count


# ---------------------------------------------------------------------------
# E - Extract
# ---------------------------------------------------------------------------
KAGGLE_FILES = [
    "cities.csv", "restaurant_types.csv", "meal_types.csv", "serve_types.csv",
    "restaurants.csv", "members.csv", "meals.csv", "orders.csv", "order_details.csv",
]
# monthly_member_totals.csv is part of the download but is NOT loaded:
# it is a derived monthly summary (computed from orders), not a source record.


def extract(data_dir: Path) -> dict[str, pd.DataFrame]:
    log.info("[E] Extract - reading original Kaggle CSV files from %s", data_dir)
    frames = {}
    for name in KAGGLE_FILES:
        path = data_dir / name
        if not path.exists():
            sys.exit(f"Missing file: {path}")
        frames[name[:-4]] = pd.read_csv(path)
        log.info("  %-22s %6d rows  %d columns", name, len(frames[name[:-4]]), frames[name[:-4]].shape[1])
    return frames


# ---------------------------------------------------------------------------
# T - Transform
# ---------------------------------------------------------------------------
def transform(raw: dict[str, pd.DataFrame]) -> dict[str, pd.DataFrame]:
    log.info("[T] Transform - cleaning and reshaping to the relational schema")
    out = {}

    # Lookup / master tables: rename the generic 'id' column to the
    # descriptive primary key name used in our schema. Kaggle ids are kept
    # unchanged so every foreign key in the other files still matches.
    out["cities"] = raw["cities"].rename(columns={"id": "city_id", "city": "city_name"})

    out["restaurant_types"] = raw["restaurant_types"].rename(columns={"id": "restaurant_type_id"})

    out["meal_types"] = raw["meal_types"].rename(columns={"id": "meal_type_id"})

    st = raw["serve_types"].rename(columns={"id": "serve_type_id"})
    fixed = (st["serve_type"] == "Desert").sum()
    st["serve_type"] = st["serve_type"].replace({"Desert": "Dessert"})  # spelling fix in source data
    log.info("  serve_types: fixed %d spelling error ('Desert' -> 'Dessert')", fixed)
    out["serve_types"] = st

    out["restaurants"] = raw["restaurants"].rename(columns={
        "id": "restaurant_id",
        "income_persentage": "income_percentage",   # typo in the Kaggle header
    })[["restaurant_id", "restaurant_name", "restaurant_type_id", "income_percentage", "city_id"]]

    members = raw["members"].rename(columns={"id": "member_id"})
    members["email"] = members["email"].str.strip()
    out["members"] = members[["member_id", "first_name", "surname", "sex", "email", "monthly_budget", "city_id"]]

    out["meals"] = raw["meals"].rename(columns={"id": "meal_id"})[
        ["meal_id", "restaurant_id", "serve_type_id", "meal_type_id", "hot_cold", "meal_name", "price"]]

    # orders: split the Kaggle 'date' / 'hour' columns into DATE and TIME,
    # round the float total to 2 decimals (money).
    orders = raw["orders"].rename(columns={"id": "order_id", "date": "order_date"})
    orders["order_time"] = orders["hour"].str.slice(0, 8)          # '11:00:00.0000000' -> '11:00:00'
    orders["total_order"] = orders["total_order"].round(2)
    out["orders"] = orders[["order_id", "order_date", "order_time", "member_id", "restaurant_id", "total_order"]]

    # order_details -> WEAK entity.
    # The Kaggle file has one row per meal *portion* (id, order_id, meal_id)
    # and no quantity or price. We:
    #   1. group identical (order_id, meal_id) rows -> quantity
    #   2. number the lines inside each order -> line_no (partial key)
    #   3. copy meals.price as the price at the time of the order
    # The Kaggle surrogate 'id' is dropped: the line is now identified by
    # its owner order plus line_no.
    od = raw["order_details"]
    lines = (od.groupby(["order_id", "meal_id"], sort=False)
               .agg(first_id=("id", "min"), quantity=("id", "size"))
               .reset_index()
               .sort_values(["order_id", "first_id"]))
    lines["line_no"] = lines.groupby("order_id").cumcount() + 1
    lines = lines.merge(out["meals"][["meal_id", "price"]], on="meal_id", how="left")
    lines = lines.rename(columns={"price": "unit_price_at_order"})
    out["order_details"] = lines[["order_id", "line_no", "meal_id", "quantity", "unit_price_at_order"]]
    log.info("  order_details: %d portion rows -> %d order lines (%d repeated meals merged into quantity)",
             len(od), len(lines), len(od) - len(lines))

    # Consistency check: the Kaggle total_order must equal the sum of the
    # line totals we just rebuilt. If not, stop: the pricing logic is wrong.
    check = (lines.assign(lt=lines.quantity * lines.unit_price_at_order)
                  .groupby("order_id").lt.sum().round(2))
    joined = out["orders"].set_index("order_id").join(check.rename("lines_total"))
    joined["lines_total"] = joined["lines_total"].fillna(0)
    mismatches = (abs(joined.total_order - joined.lines_total) > 0.01).sum()
    empty = int((joined.lines_total == 0).sum())
    log.info("  orders: %d orders, %d empty orders with no lines (kept, assumed abandoned), %d total mismatches",
             len(joined), empty, mismatches)
    if mismatches:
        sys.exit("total_order does not match the order lines - aborting")

    return out


# ---------------------------------------------------------------------------
# L - Load
# ---------------------------------------------------------------------------
LOAD_ORDER = [  # parents before children so every FK already has its target
    "cities", "restaurant_types", "meal_types", "serve_types",
    "restaurants", "members", "meals", "orders", "order_details",
]


def load(engine, tables: dict[str, pd.DataFrame]) -> None:
    log.info("[L] Load - inserting Kaggle data in foreign-key order")
    for name in LOAD_ORDER:
        df = tables[name]
        start = time.time()
        df.to_sql(name, engine, if_exists="append", index=False, chunksize=2000, method="multi")
        log.info("  %-18s %6d rows  (%.1fs)", name, len(df), time.time() - start)


# ---------------------------------------------------------------------------
# Verify
# ---------------------------------------------------------------------------
FK_CHECKS = {
    "restaurants.restaurant_type_id": "SELECT COUNT(*) FROM restaurants r LEFT JOIN restaurant_types t USING (restaurant_type_id) WHERE t.restaurant_type_id IS NULL",
    "restaurants.city_id": "SELECT COUNT(*) FROM restaurants r LEFT JOIN cities c USING (city_id) WHERE c.city_id IS NULL",
    "members.city_id": "SELECT COUNT(*) FROM members m LEFT JOIN cities c USING (city_id) WHERE c.city_id IS NULL",
    "meals.restaurant_id": "SELECT COUNT(*) FROM meals m LEFT JOIN restaurants r USING (restaurant_id) WHERE r.restaurant_id IS NULL",
    "orders.member_id": "SELECT COUNT(*) FROM orders o LEFT JOIN members m USING (member_id) WHERE m.member_id IS NULL",
    "orders.restaurant_id": "SELECT COUNT(*) FROM orders o LEFT JOIN restaurants r USING (restaurant_id) WHERE r.restaurant_id IS NULL",
    "order_details.order_id": "SELECT COUNT(*) FROM order_details d LEFT JOIN orders o USING (order_id) WHERE o.order_id IS NULL",
    "order_details.meal_id": "SELECT COUNT(*) FROM order_details d LEFT JOIN meals m USING (meal_id) WHERE m.meal_id IS NULL",
    "payments.order_id": "SELECT COUNT(*) FROM payments p LEFT JOIN orders o USING (order_id) WHERE o.order_id IS NULL",
    "delivery_orders.city_id": "SELECT COUNT(*) FROM delivery_orders d LEFT JOIN cities c USING (city_id) WHERE c.city_id IS NULL",
}


def verify(conn) -> bool:
    log.info("[V] Verify")
    ok = True
    rows = conn.execute(text(
        "SELECT table_name, table_rows FROM information_schema.tables "
        "WHERE table_schema = DATABASE() ORDER BY table_name")).fetchall()
    log.info("  %-20s %8s", "table", "rows")
    for (name, _) in rows:
        n = conn.execute(text(f"SELECT COUNT(*) FROM `{name}`")).scalar()
        log.info("  %-20s %8d", name, n)
    for label, sql in FK_CHECKS.items():
        orphans = conn.execute(text(sql)).scalar()
        if orphans:
            ok = False
        log.info("  FK %-32s orphans: %d", label, orphans)
    bad_totals = conn.execute(text(
        "SELECT COUNT(*) FROM orders o LEFT JOIN "
        "(SELECT order_id, SUM(line_total) s FROM order_details GROUP BY order_id) d USING (order_id) "
        "WHERE ABS(o.total_order - COALESCE(d.s, 0)) > 0.01")).scalar()
    log.info("  orders whose total_order <> SUM(line_total): %d", bad_totals)
    return ok and bad_totals == 0


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main() -> None:
    load_dotenv(HERE / ".env")
    p = argparse.ArgumentParser(description="Load the Kaggle CSVs into the MySQL database.")
    p.add_argument("--host", default=os.getenv("MYSQL_HOST", "127.0.0.1"))
    p.add_argument("--port", type=int, default=int(os.getenv("MYSQL_PORT", "3306")))
    p.add_argument("--user", default=os.getenv("MYSQL_USER", "root"))
    p.add_argument("--password", default=os.getenv("MYSQL_PASSWORD"))
    p.add_argument("--database", default=os.getenv("MYSQL_DATABASE", DEFAULT_DB))
    p.add_argument("--data-dir", type=Path, default=HERE / "Kaggle_Data")
    p.add_argument("--ddl", type=Path, default=HERE / "sql" / "01_schema.sql")
    p.add_argument("--dml", type=Path, default=HERE / "sql" / "02_extra_data.sql")
    p.add_argument("--reset", action="store_true", help="drop the target database first if it exists")
    args = p.parse_args()

    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s  %(message)s", datefmt="%H:%M:%S",
        handlers=[logging.StreamHandler(sys.stdout),
                  logging.FileHandler(HERE / "etl_load.log", mode="w", encoding="utf-8")])

    if args.password is None:
        import getpass
        args.password = getpass.getpass(f"MySQL password for {args.user}@{args.host}: ")
    if not re.fullmatch(r"[A-Za-z0-9_]+", args.database):
        sys.exit("Database name may only contain letters, digits and _")

    t0 = time.time()
    raw = extract(args.data_dir)
    tables = transform(raw)

    server = create_engine(URL.create("mysql+pymysql", username=args.user, password=args.password,
                                      host=args.host, port=args.port), future=True)
    with server.begin() as conn:
        version = conn.execute(text("SELECT VERSION()")).scalar()
        log.info("Connected to MySQL %s at %s:%s", version, args.host, args.port)
        exists = conn.execute(text("SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name = :d"),
                              {"d": args.database}).scalar()
        if exists and not args.reset:
            sys.exit(f"Database '{args.database}' already exists. Re-run with --reset to rebuild it.")
        conn.exec_driver_sql(f"DROP DATABASE IF EXISTS `{args.database}`")
        conn.exec_driver_sql(f"CREATE DATABASE `{args.database}` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci")

    engine = create_engine(URL.create("mysql+pymysql", username=args.user, password=args.password,
                                      host=args.host, port=args.port, database=args.database),
                           future=True)

    log.info("[DDL] Creating schema")
    with engine.begin() as conn:
        run_sql_file(conn, args.ddl, args.database, skip_db_statements=True)

    load(engine, tables)

    log.info("[DML] Loading custom tables (coupons, payments, reviews, dine-in, delivery)")
    with engine.begin() as conn:
        run_sql_file(conn, args.dml, args.database, skip_db_statements=True)

    with engine.connect() as conn:
        ok = verify(conn)

    log.info("Finished in %.1fs - %s", time.time() - t0, "ALL CHECKS PASSED" if ok else "CHECKS FAILED")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
