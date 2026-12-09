"""
Downloads the Olist Brazilian E-Commerce dataset into data/raw/.

The files are ~125 MB in total so they're not committed to the repo.
Source: Olist's own public GitHub repo (same files as the Kaggle version,
https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce, CC BY-NC-SA 4.0).

    python scripts/download_data.py
"""
from pathlib import Path
from urllib.request import urlretrieve

BASE = "https://raw.githubusercontent.com/olist/work-at-olist-data/master/datasets/"
FILES = [
    "olist_customers_dataset.csv",
    "olist_geolocation_dataset.csv",
    "olist_order_items_dataset.csv",
    "olist_order_payments_dataset.csv",
    "olist_order_reviews_dataset.csv",
    "olist_orders_dataset.csv",
    "olist_products_dataset.csv",
    "olist_sellers_dataset.csv",
    "product_category_name_translation.csv",
]

RAW = Path(__file__).resolve().parents[1] / "data" / "raw"


def main():
    RAW.mkdir(parents=True, exist_ok=True)
    for name in FILES:
        dest = RAW / name
        if dest.exists():
            print(f"already have {name}")
            continue
        print(f"downloading {name} ...")
        urlretrieve(BASE + name, dest)
    print("done")


if __name__ == "__main__":
    main()
