CREATE OR REPLACE TABLE silver_table
USING DELTA
LOCATION 'data/silver/silver_table'
AS 
SELECT
  asin,
  TRIM(INITCAP(title))         AS title,
  imgUrl                       AS img_url,
  productURL                   AS product_url,
  CASE 
     WHEN stars = 0 THEN NULL 
     ELSE stars 
     END AS stars, 
  reviews, 
  price,
  isBestSeller                 AS is_best_seller,
  boughtInLastMonth            AS bought_in_last_month,
  TRIM(INITCAP(categoryName))  AS category_name,
  CASE
    WHEN (stars IS NULL AND reviews IS NULL)   THEN TRUE
    WHEN stars > 5 OR stars < 0                THEN TRUE
    WHEN categoryName LIKE 'http%'             THEN TRUE
    WHEN categoryName LIKE '%://%'             THEN TRUE
    WHEN reviews < 0                           THEN TRUE
    ELSE FALSE
  END AS _is_malformed,
  CASE WHEN reviews > 0 THEN TRUE ELSE FALSE END AS is_rated,
  CURRENT_TIMESTAMP()          AS _ingested_date,
  regexp_extract(_source_file, '([^/]+)$', 1) AS _source_file
FROM bronze_table