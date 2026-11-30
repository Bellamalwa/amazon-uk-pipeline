CREATE OR REPLACE TABLE top_rated
USING DELTA
LOCATION 'data/gold/top_rated'
AS
SELECT asin, title, category_name, stars, reviews, price
FROM silver_table
WHERE is_rated = TRUE AND _is_malformed = FALSE
ORDER BY stars DESC, reviews DESC
LIMIT 10;

CREATE OR REPLACE TABLE top_reviewed
USING DELTA
LOCATION 'data/gold/top_reviewed'
AS
SELECT asin, title, category_name, stars, reviews, price
FROM silver_table
WHERE _is_malformed = FALSE
ORDER BY reviews DESC
LIMIT 10;

CREATE OR REPLACE TABLE most_expensive
USING DELTA
LOCATION 'data/gold/most_expensive'
AS
SELECT asin, title, category_name, price, stars, reviews
FROM silver_table
WHERE _is_malformed = FALSE
  AND price > 0
  AND price < 10000
  AND title NOT LIKE '%Test%'
ORDER BY price DESC
LIMIT 10;


CREATE OR REPLACE TABLE category_stats
USING DELTA
LOCATION 'data/gold/category_stats'
AS
SELECT
  category_name,
  COUNT(*)        AS product_count,
  AVG(stars)      AS avg_stars,
  AVG(price)      AS avg_price,
  SUM(reviews)    AS total_reviews
FROM silver_table
WHERE is_rated = TRUE
  AND _is_malformed = FALSE
GROUP BY category_name
HAVING COUNT(*) >= 100
ORDER BY avg_stars DESC
LIMIT 10;

CREATE OR REPLACE TABLE bestsellers
USING DELTA
LOCATION 'data/gold/bestsellers'
AS
SELECT
  asin,
  title,
  category_name,
  bought_in_last_month,
  stars,
  reviews,
  price
FROM silver_table
WHERE is_best_seller = TRUE
  AND _is_malformed = FALSE
ORDER BY bought_in_last_month DESC
LIMIT 10;

