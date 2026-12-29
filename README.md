# Food-Ordering Database and ETL Pipeline

A MySQL database for an online food-ordering platform, filled by a Python script that cleans raw CSV files and checks the result.

**MySQL 8 · Python · pandas · SQLAlchemy** | University team project, team of 6, 2026

| 36,000 orders | 14 tables | 17 foreign keys | 6 triggers | 18 business queries |
|---|---|---|---|---|

[Why](#why-this-project) · [Pipeline](#pipeline) · [Data model](#data-model) · [Results](#sample-results) · [Run it](#run-it) · [Limits](#known-limits)

## Why this project?

Raw CSV files can repeat rows, contain typos and accept data that makes no sense. This project turns them into a database that checks its own rules.

| Problem in raw data | What we did |
|---|---|
| One row for every meal portion | Merged repeats into a quantity: 70,577 rows to 64,959 |
| No price stored with each order line | Saved the meal price on the line |
| Spelling mistakes (`Desert`, `income_persentage`) | Fixed them during loading |
| Totals might not match the order lines | The script stops if any order total is wrong |

## Pipeline

```mermaid
flowchart LR
    A[Kaggle CSV files] --> B[Extract<br>read with pandas]
    B --> C[Transform<br>clean, merge, check totals]
    C --> D[Load<br>parents before children]
    D --> E[Add sample records]
    E --> F[Verify<br>row counts, links, totals]
```

One command runs every step: [`etl_load.py`](etl_load.py).

## Data model

```mermaid
erDiagram
    cities ||--o{ members : has
    cities ||--o{ restaurants : has
    cities ||--o{ delivery_orders : receives
    restaurant_types ||--o{ restaurants : groups
    restaurants ||--o{ meals : sells
    meal_types ||--o{ meals : groups
    serve_types ||--o{ meals : groups
    members ||--o{ orders : places
    restaurants ||--o{ orders : receives
    promotion_coupons |o--o{ orders : discounts
    orders ||--o{ order_details : contains
    meals ||--o{ order_details : appears_in
    orders ||--o| payments : paid_by
    orders ||--o| dine_in_orders : may_be
    orders ||--o| delivery_orders : may_be
    members ||--o{ reviews : writes
    restaurants ||--o{ reviews : gets
```

<details>
<summary><b>Rules enforced by the 6 triggers</b></summary>

| Rule | Checked on |
|---|---|
| A meal must belong to the restaurant of its order | adding and changing an order line |
| An order with meals cannot move to another restaurant | changing an order |
| A meal already ordered cannot move to another restaurant | changing a meal |
| A review needs an earlier completed order at that restaurant | adding and changing a review |

</details>

## Sample results

Real output from the loaded database. Amounts are in Israeli shekels (ILS).

**Monthly orders, January to June 2020** (orders with at least one meal)

| Month | Orders | Order value (ILS) | Average |
|---|---|---|---|
| Jan | 5,207 | 538,077 | 103.34 |
| Feb | 4,697 | 484,116 | 103.07 |
| Mar | 5,548 | 559,425 | 100.83 |
| Apr | 4,962 | 506,944 | 102.17 |
| May | 5,171 | 543,189 | 105.05 |
| Jun | 5,058 | 518,959 | 102.60 |

**Peak hours:** about 82% of orders with meals start at lunch (11:00 to 13:59) or dinner (19:00 to 21:59).

All 18 queries are in [`sql/03_queries.sql`](sql/03_queries.sql). They use joins, subqueries, `UNION`, `INTERSECT` and window functions.

## Run it

You need Python 3.10 or newer and MySQL 8.0.31 or newer.

1. Download the [Restaurants & Members & Orders dataset](https://www.kaggle.com/datasets/vainero/restaurants-customers-orders-dataset) and put the CSV files in `Kaggle_Data/`.
2. Then:

```bash
pip install -r requirements.txt
python etl_load.py --user root
```

The script asks for your password and should end with `ALL CHECKS PASSED`. To rebuild an existing database, add `--reset`. This **deletes** that database first.

3. Run `sql/03_queries.sql` in MySQL.

## Known limits

- The coupon, payment, review and delivery records are made-up sample data.
- The data has no order status, so we assume the 5,218 orders with no meals were abandoned.
- The results describe this dataset only, not a real business.
