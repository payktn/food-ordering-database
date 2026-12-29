# SQL

The database design is kept apart from the Python loader so it can be read and reviewed on its own.

- The **schema** defines tables, keys and rules.
- The **extra data** adds sample records that the Kaggle files do not include.
- The **queries** answer business questions once the data is loaded.

You do not need to run the first two by hand. `etl_load.py` runs them for you.
