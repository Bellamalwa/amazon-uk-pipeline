from pathlib import Path
from spark_session import get_spark

spark = get_spark()
spark.sparkContext.setLogLevel("ERROR")

df = spark.read.format("delta").load("data/bronze/bronze_table")
df.createOrReplaceTempView("bronze_table")

spark.sql(Path("sql/silver.sql").read_text())

print("Silver done.")
