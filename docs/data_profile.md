# Data Profile — Amazon UK (Bronze → Silver)

## Dataset
- **Rows:** 2,222,742
- **Source:** one CSV, product-level (one row per ASIN)
- **Fields:** asin, title, imgUrl, productURL, stars, reviews, price, isBestSeller, boughtInLastMonth, categoryName

## Finding 1: Column-shift damage is small (~1%)
Some CSV rows have unescaped commas in `title`, which pushes every subsequent
value one column over. `TRY_CAST` converts the unparseable values to NULL
instead of crashing the job.

| Field | NULL count | % of rows |
| :--- | ---: | ---: |
| stars | 22,061 | 1.0% |
| price | 7,908 | 0.4% |
| reviews | 22,076 | 1.0% |
| boughtInLastMonth | 19,510 | 0.9% |

## Finding 2: `stars = 0` means "unrated", not "rated 0"
- 1,163,571 rows (52.3%) have `stars = 0`.
- Cross-check: **every** row with `stars = 0` also has `reviews = 0`.
  There are zero rows with `stars = 0 AND reviews > 0`, and zero with
  `stars > 0 AND reviews = 0`.
- Conclusion: `0` is a placeholder for "no rating yet". Averaging it in
  would drag down every product's score. Silver converts `stars = 0 → NULL`.

| Category | Rows |
| :--- | ---: |
| stars=0, reviews=0 (unrated) | 1,163,571 |
| stars>0, reviews>0 (rated) | 1,037,081 |
| null (malformed) | 22,090 |

## Finding 3: Impossible values that still parse
`TRY_CAST` catches values that **can't** parse. It does **not** catch values
that parse but are impossible. Profiling Gold surfaced three cases:

| Signal | Example | Rule added to Silver |
| :--- | :--- | :--- |
| Stars > 5 | `stars = 25.0` | `_is_malformed = TRUE` |
| URL in category | `categoryName = 'https://...'` | `_is_malformed = TRUE` |
| Negative reviews | `reviews < 0` | `_is_malformed = TRUE` |

## Finding 4: Price is unreliable at the high end (dropped `most_expensive`)
The "top 10 by price" query returned only junk:
- **Sentinel values:** 8 rows at exactly £9,999.00
- **Test listings:** `Hb Fba Test Treadmill` at £100,000
- **Parse errors:** a CPU listed at £77,752

The price field is reliable for **averages** (used in `category_stats`:
£6.92 for paper, £288 for snowboards) but not for **rankings**.
`most_expensive` was dropped and this finding documented.

## Finding 5: `top_reviewed` is dominated by one product family
The top 10 by review count are all **Amazon Basics batteries**, sharing a
single review count (1,356,658) in the source. This is a scraper artifact —
the variants share one listing. The query is correct; the output is not
useful as a "top 10" list. Documented, not filtered.

## Silver rules (derived from the findings)
1. `stars = 0` → NULL (unrated). Keep `reviews = 0` as 0.
2. `_is_malformed = TRUE` when: both stars and reviews are NULL, OR
   `stars > 5`, OR `stars < 0`, OR `reviews < 0`, OR `categoryName LIKE 'http%'`.
3. `is_rated = (reviews > 0)`.
4. `TRIM(INITCAP(title))`, `TRIM(INITCAP(categoryName))`.
5. `_source_file` = filename only (regexp_extract).