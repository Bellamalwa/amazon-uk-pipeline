from pathlib import Path
from spark_session import get_spark

spark = get_spark()
spark.sparkContext.setLogLevel("ERROR")

df = spark.read.format("delta").load("data/silver/silver_table")
df.createOrReplaceTempView("silver_table")

sql_text = Path("sql/gold.sql").read_text()
statements = [s.strip() for s in sql_text.split(";") if s.strip()]

for stmt in statements:
    spark.sql(stmt)

print("Gold done.")