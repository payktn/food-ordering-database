# Food-Ordering Database and ETL Pipeline

A MySQL database for an online food-ordering platform, loaded with a Python ETL pipeline. University team project (team of 6, 2026).

**Stack:** MySQL 8, Python, pandas, SQLAlchemy

## Highlights
- 14 tables, 17 foreign keys and 6 business-rule triggers
- Loads 36,000 orders, checking order totals against their line items
- Merges repeated meals into a quantity field (70,577 rows to 64,959)
- 18 business queries using joins, subqueries, set operators and window functions

## My role
Team lead. I built most of the work with AI assistance, assigned tasks and ran team reviews.

## Run it
1. Download the [Restaurants & Members & Orders dataset](https://www.kaggle.com/datasets/vainero/restaurants-customers-orders-dataset) and put the CSV files in `Kaggle_Data/`.
2. Then:
```bash
pip install -r requirements.txt
python etl_load.py --user root
```
3. Run `sql/03_queries.sql` in MySQL.

The extra coupon, payment, review and delivery records are made-up sample data.
