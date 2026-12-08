import time
from datetime import date, timedelta

from python_transforms.utils.elexon import fetch

from transforms.api import transform_df, Output
from transforms.external.systems import external_systems, Source
from pyspark.sql import types as T

DAYS_BACK = 7

SCHEMA = T.StructType(
    [
        T.StructField("dataset", T.StringType()),
        T.StructField("publishTime", T.StringType()),
        T.StructField("startTime", T.StringType()),
        T.StructField("settlementDate", T.StringType()),
        T.StructField("settlementPeriod", T.IntegerType()),
        T.StructField("fuelType", T.StringType()),
        T.StructField("generation", T.DoubleType()),
    ]
)




@external_systems(rest_api_source=Source("ri.magritte..source.a3dd86ce-6238-4c10-9c26-37846632f668"))
@transform_df(Output("/johnshiv-142d1e/UK Grid Resilience Monitor/raw/fuelhh"))
def compute(rest_api_source, ctx):
    connection = rest_api_source.get_https_connection()
    client = connection.get_client()
    url = connection.url.rstrip("/") + "/bmrs/api/v1/datasets/FUELHH"

    today = date.today()
    all_rows = []
    for offset in range(DAYS_BACK, 0, -1):        # 7 days ago up to yesterday
        day = today - timedelta(days=offset)
        all_rows.extend(
            fetch(
                client,
                connection.url,
                "FUELHH",
                {
                    "settlementDateFrom": day.isoformat(),
                    "settlementDateTo": day.isoformat(),

                },        
            )
        )
        time.sleep(0.5)                           # don't strangle the API

    for row in all_rows:
        if row.get("generation") is not None:
            row["generation"] = float(row["generation"])

    return ctx.spark_session.createDataFrame(all_rows, schema=SCHEMA)
