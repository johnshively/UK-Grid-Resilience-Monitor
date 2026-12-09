from transforms.api import transform_df, Input, Output
from pyspark.sql import functions as F


@transform_df(
    Output("/johnshiv-142d1e/UK Grid Resilience Monitor/clean/freq"),
    raw=Input("/johnshiv-142d1e/UK Grid Resilience Monitor/raw/freq"),
)
def compute(raw):
    return (
        raw
        .withColumn("measurement_time", F.to_timestamp("measurementTime"))
        .filter(F.col("measurement_time").isNotNull() & F.col("frequency").isNotNull())
        .filter(F.col("frequency").between(47.0, 53.0))
        .dropDuplicates(["measurement_time"])
        .select("measurement_time", "frequency")
    )