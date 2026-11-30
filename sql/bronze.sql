
CREATE OR REPLACE TABLE bronze_table 
USING DELTA   
LOCATION  'data/bronze/bronze_table'
AS 
    SELECT
      CAST(asin AS VARCHAR(20)) AS asin,
      CAST(title AS VARCHAR(200)) AS title,
      CAST(imgUrl AS VARCHAR(200)) AS imgUrl,
      CAST(productURL AS VARCHAR(200)) AS productURL,
      TRY_CAST(stars AS DECIMAL(3,1)) AS stars,
      TRY_CAST(reviews AS INT) AS reviews,
      TRY_CAST(price AS DECIMAL(10,2)) AS price,
      TRY_CAST(isBestSeller AS BOOLEAN) AS isBestSeller,
      TRY_CAST(boughtInLastMonth AS INT) AS boughtInLastMonth,
      CAST(categoryName AS VARCHAR(100)) AS categoryName,
      CURRENT_TIMESTAMP() AS _ingested_date,
      input_file_name() AS _source_file
FROM raw_csv;













