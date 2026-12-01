# Amazon UK Product Analytics — Medallion Pipeline

End-to-end data pipeline on a Medallion architecture (Bronze → Silver → Gold),
built locally with PySpark + Delta Lake. **2,222,742 Amazon UK products**,
cleaned with documented business rules, and modelled into four Gold tables
answering real business questions.

> 2.2M products. 52% unrated, 1% with shifted CSV columns.
> Built Bronze → Silver → Gold; dropped one Gold table because the
price field was unreliable at the high end.

# Download the dataset from Kaggle:
> https://www.kaggle.com/datasets/asaniczka/amazon-products-dataset-2023-1-4m-products
> Save it as data/raw/amz_uk_processed_data.csv
> The CSV (621 MB) is not committed — it exceeds GitHub's file size limit.
> Download it from the link above, place it in `data/raw/`, then run the pipeline.

## Architecture

CSV (data/raw/)
    │
    ▼
Bronze  ── raw load, TRY_CAST, _source_file, _ingested_at
    │      (2,222,742 rows, no cleaning)
    ▼
Silver  ── stars=0→NULL, _is_malformed, is_rated,
    │      trimmed text, filename extracted
    ▼
Gold    ── 4 aggregate tables answering business questions


| Layer | Table | Rows | What it does |
| :--- | :--- | ---: | :--- |
| Bronze | `bronze_table` | 2,222,742 | Raw CSV, types cast, provenance columns |
| Silver | `silver_table` | 2,222,742 | Cleaned, flags, business rules applied |
| Gold | `top_rated` | 10 | Best-rated products (rated only) |
| Gold | `top_reviewed` | 10 | Most-reviewed products |
| Gold | `category_stats` | 10 | Avg stars / price / reviews per category (≥100 products) |
| Gold | `bestsellers` | 10 | Top by `bought_in_last_month` |

### Containerization
The pipeline runs in Docker (Python 3.12 + OpenJDK 21 + PySpark + Delta Lake).
- `Dockerfile` — image definition (Java 21 via `default-jdk`, since Debian 13
  dropped OpenJDK 17)
- `.dockerignore` — keeps the 621MB source CSV and generated tables out of the image
- `docker-compose.yml` — bind-mounts `./data:/app/data` so Delta tables persist
  on the host and are inspectable between runs

## Business questions answered

| Question | Gold table |
| :--- | :--- |
| Top 10 products by rating | `top_rated` |
| Top 10 products by review count | `top_reviewed` |
| Which categories have the best reviews | `category_stats` |
| Top 5 categories by average price | `category_stats` |
| Average stars per product | Silver (`AVG(stars)` per ASIN) |
| Top bestsellers | `bestsellers` |
| Products bought last month | `bestsellers` (`bought_in_last_month`) |
| Most expensive products | **Dropped** — see Finding 4 |

## Data quality findings

Full write-up in [`docs/data_profile.md`](docs/data_profile.md).

1. **Column-shift damage (~1%)** — unescaped commas in `title` push
   subsequent values one column over. `TRY_CAST` converts unparseable
   values to NULL instead of crashing. Stars NULL: 1.0%, price NULL: 0.4%.

2. **`stars = 0` means "unrated"** — 52.3% of rows (1,163,571) have
   `stars = 0`, and **every one** also has `reviews = 0`. Zero rows have
   `stars = 0 AND reviews > 0`. Silver converts `stars = 0 → NULL` so
   averages ignore unrated products.

3. **Impossible values that still parse** — `TRY_CAST` catches what can't
   parse, not what shouldn't exist. Added business rules to Silver:
   `stars > 5`, negative reviews, URLs in `categoryName` → `_is_malformed`.

4. **Price is unreliable at the high end** — "top 10 by price" returned
   only junk: 8 rows at the £9,999 sentinel, one £100,000 test listing,
   one £77,752 parse error. Price is reliable for **averages** (used in
   `category_stats`) but not **rankings**. `most_expensive` was dropped
   and documented — a data-quality finding, not a pipeline limitation.

5. **`top_reviewed` is dominated by one family** — all 10 rows are Amazon
   Basics batteries sharing a single review count (1,356,658) in the
   source. A scraper artifact. The query is correct; the output is
   documented as not useful as a "top 10" list.

## How to run

## Option A — Docker (recommended, no local install needed)

Requirements: Docker Desktop only.

docker compose up --build                              # Bronze
docker compose run --rm pipeline python src/silver.py  # Silver
docker compose run --rm pipeline python src/gold.py    # Gold

Outputs land in `data/bronze/`, `data/silver/`, `data/gold/` on your host
(bind mount), so you can inspect the Delta tables directly.

### Option B — Local (requires Python 3.12 + Java 17+)

```bash
# 1. Install dependencies
pip install -r requirements.txt

# 2. Put the source CSV in data/raw/
#    amz_uk_processed_data.csv (Amazon UK Products dataset, Kaggle)

# 3. Run the pipeline, one layer at a time
python src/bronze.py      # → data/bronze/bronze_table
python src/silver.py      # → data/silver/silver_table
python src/gold.py        # → data/gold/{top_rated,top_reviewed,category_stats,bestsellers}
```

Each script prints `<Layer> done.` on success. Spark startup logs above
that line are normal — ignore them.

**Explore in the notebook:** open `src/scratch.ipynb`, run the setup cell,
then any `SELECT` against the tables.

## Project structure

```
amazon-uk-pipeline/
├── Dockerfile                   ← image definition
├── .dockerignore                ← excludes data/, .venv/, .git/
├── docker-compose.yml           ← service + data volume
├── data/
│   ├── raw/                     ← source CSV (not committed)
│   ├── bronze/bronze_table/     ← generated
│   ├── silver/silver_table/     ← generated
│   └── gold/                    ← generated (4 tables)
├── docs/
│   ├── data_profile.md          ← findings write-up
│   └── profile_log.txt          ← raw query output
├── sql/
│   ├── bronze.sql               ← raw load logic
│   ├── silver.sql               ← cleaning rules
│   └── gold.sql                 ← 4 Gold tables, separated by ;
├── src/
│   ├── spark_session.py         ← Spark + Delta setup (written once)
│   ├── bronze.py                ← runs bronze.sql
│   ├── silver.py                ← runs silver.sql
│   ├── gold.py                  ← splits gold.sql on ; and runs each
│   └── scratch.ipynb            ← exploration notebook
├── requirements.txt
└── README.md
```

## Design decisions

- **SQL for logic, Python for orchestration.** Each layer is a `.sql` file
  (the logic) run by a `.py` file (reads the previous layer as a Delta
  table, registers a temp view, executes the SQL). The Python is ~10 lines
  per layer; the SQL is where the work happens.
- **`TRY_CAST` everywhere in Bronze.** Bad values become NULL instead of
  crashing the job — Bronze's job is "never lose a row."
- **Business rules in Silver, not Gold.** `stars > 5`, URL categories,
  negative reviews are flagged once in `_is_malformed`, so every Gold
  table inherits the same definition of "valid row."
- **`HAVING COUNT(*) >= 100` for category stats.** 3,046 of 3,421
  categories have fewer than 10 products — an average over 3 rows is
  noise. Filtering to ≥100 leaves 295 meaningful categories.
- **Dropped `most_expensive` rather than over-filtering.** Adding three
  price filters to make a junk table "look okay" would hide the real
  finding: the price field is unreliable for rankings. Documenting the
  limitation is stronger than forcing an answer.

## Sample outputs

### `bestsellers` — top by `bought_in_last_month`

| asin | title | category | bought_in_last_month | stars | price |
| :--- | :--- | :--- | ---: | ---: | ---: |
| B01JS6YLQK | Regina Blitz Household Towel, 560 Super-sized... | Grocery | 30,000 | 4.8 | £14.99 |
| B00BSYR7K8 | Earth Rated Dog Poo Bags, New Look... | Pet Supplies | 20,000 | 4.7 | £13.74 |
| B001ETUD5I | Nizoral Anti-dandruff Shampoo... | Health & Personal Care | 20,000 | 4.6 | £6.82 |

Recognisable UK bestsellers — household essentials, pet supplies, health products.
(`bought_in_last_month` is bucketed in the source: 20K, 30K, not exact.)

### `category_stats` — average rating and price per category (≥100 products)

| category | products | avg_stars | avg_price | total_reviews |
| :--- | ---: | ---: | ---: | ---: |
| Handmade Baby Products | 544 | 4.67 | £20.99 | 2,950 |
| Handmade Artwork | 2,669 | 4.66 | £12.73 | 12,416 |
| Made In Italy Handmade | 278 | 4.63 | £55.89 | 1,364 |

The `HAVING COUNT(*) >= 100` filter leaves 295 meaningful categories out of 3,421 —
the other 3,046 have fewer than 10 products, where an average is noise.

### `top_rated` — best-rated products (rated only)

| asin | title | category | stars | reviews | price |
| :--- | :--- | :--- | ---: | ---: | ---: |
| B0CD14NYGK | Pocbuds Wireless Earbuds, Bluetooth 5.3... | Headphones & Earphones | 5.0 | 436 | £29.99 |
| B0CGNSBPRG | Hkerr Wireless Earbuds, 50hrs Playtime... | Headphones & Earphones | 5.0 | 248 | £24.99 |
| B07TTT2CLY | Personalised New Baby Gift \| On The Day You Were... | Birthday Gifts | 5.0 | 211 | £10.00 |

Sorted by `stars DESC, reviews DESC` — a 5.0 with 436 reviews ranks above a 5.0 with 2 reviews.

### `top_reviewed` — most-reviewed products

| asin | title | category | stars | reviews | price |
| :---       | :---                                               | :---                   | ---:| ---:      | ---:   |
| B00LH3DMUO | Amazon Basics AAA 1.5 Volt Performance Alkaline... | Household Batteries... | 4.6 | 1,356,658 | £15.81 |
| B00O869KJE | Amazon Basics AA 1.5 Volt Performance Alkaline... | Household Batteries... | 4.6 | 1,356,658 | £6.12 |
| B01B8R6V2E | Amazon Basics AAA 1.5 Volt Performance Alkaline... | Household Batteries... | 4.6 | 1,356,658 | £25.92 |

All 10 rows are Amazon Basics battery variants sharing one review count in the source —
a scraper artifact (see Finding 5). The query is correct; the output is not useful as a
"top 10" list, and this is documented rather than filtered.

## What I'd extend

- **Incremental loading** — `COPY INTO` (Databricks) or a watermark
  (`WHERE _ingested_at > last_run`) for new CSV drops.
- **SCD Type 2** — if the source starts emitting product updates (price
  changes, category re-assignments), track history with
  `valid_from` / `valid_to` / `is_current`.
- **Dashboard** — Databricks AI/BI or Streamlit over the four Gold tables.
  Less compelling for this dataset (no time dimension), but doable.
- **Tests** — pytest for the Silver rules (`stars = 0 → NULL`,
  `_is_malformed` cases, `is_rated`).

## Tech

PySpark 4.2, Delta Lake 4.4, Java 17, Python 3.12, VS Code + Jupyter.
No cloud dependency — runs entirely on a laptop.
