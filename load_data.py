"""Download the public Olist dataset and build the local olist.duckdb.

The dataset is the "Brazilian E-Commerce Public Dataset by Olist": about 100k
real orders placed on Brazilian marketplaces between 2016 and 2018.

The CSV files are NOT committed -- this script fetches them, so the repository
stays small and anyone can reproduce the database with one command:

    python load_data.py

Running it again is safe: every table is recreated from scratch.
"""

from __future__ import annotations

import sys
from pathlib import Path

import duckdb

DATABASE = Path(__file__).parent / "olist.duckdb"

SOURCE = (
    "https://huggingface.co/datasets/aviahYadler/Olist_Ecommerce_Dataset/"
    "resolve/main/"
)

# table name -> source file
TABLES = {
    "pedidos": "olist_orders_dataset.csv",
    "itens": "olist_order_items_dataset.csv",
    "pagamentos": "olist_order_payments_dataset.csv",
    "avaliacoes": "olist_order_reviews_dataset.csv",
    "clientes": "olist_customers_dataset.csv",
    "vendedores": "olist_sellers_dataset.csv",
    "produtos": "olist_products_dataset.csv",
    "geolocalizacao": "olist_geolocation_dataset.csv",
    "categorias": "product_category_name_translation.csv",
}


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    print(f"Building {DATABASE.name} from the public source...\n")

    with duckdb.connect(str(DATABASE)) as con:
        con.sql("INSTALL httpfs; LOAD httpfs;")
        for table, filename in TABLES.items():
            print(f"  {table:16} <- {filename}", end="", flush=True)
            con.sql(f"DROP TABLE IF EXISTS {table}")
            con.sql(
                f"CREATE TABLE {table} AS "
                f"SELECT * FROM read_csv_auto('{SOURCE}{filename}')"
            )
            rows = con.sql(f"SELECT COUNT(*) FROM {table}").fetchall()[0][0]
            print(f"  ({rows:>7} rows)")

    size = DATABASE.stat().st_size / 1024 / 1024
    print(f"\nDone. {DATABASE.name} is {size:.1f} MB.")
    print(r'Peek at it with:  .\sql.ps1 "SHOW TABLES"')
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
