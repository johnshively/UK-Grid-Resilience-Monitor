from transforms.api import transform_df, Input, Output
from pyspark.sql import functions as F



@transform_df(
    Output ("/johnshiv-142d1e/UK Grid Resilience Monitor/clean/fuelhh"),
    raw = Input("/johnshiv-142d1e/UK Grid Resilience Monitor/raw/fuelhh"),
)


def compute(raw):
    return(
        raw
        .withColumn("start_time", F.to_timestamp("startTime"))
        .filter(F.col("start_time").isNotNull() & F.col("generation").isNotNull())
        .dropDuplicates(["start_time", "fuelType"])
        .withColumn("source_type", F.when(F.col("fuelType").like("INT%"), "interconnector").otherwise("generation"))
        .select(F.col("fuelType").alias("fuel_type"), "start_time", F.col("settlementDate").alias("settlement_date"), F.col("settlementPeriod").alias("settlement_period")
        , "source_type", F.col("generation").alias("mw"))


    )