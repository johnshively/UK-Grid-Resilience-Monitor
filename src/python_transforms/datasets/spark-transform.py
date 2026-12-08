import time
from datetime import date, timedelta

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


def fetch_day(client, url, day, max_retries=3):
    """Fetch one settlement day of FUELHH, with max 3 retries if limited"""
    params = {
        "settlementDateFrom": day.isoformat(),
        "settlementDateTo": day.isoformat(),
        "format": "json",
    }

    for attempt in range(max_retries):
        response = client.get(url, params=params, headers={"accept": "application/json"})
        if response.status_code == 429:  # too many requests: wait, then retry
            time.sleep(2**attempt)
            continue
        response.raise_for_status()
        return response.json().get("data", [])
    response.raise_for_status()  # still failing after retries
    return []


@external_systems(rest_api_source=Source("ri.magritte..source.a3dd86ce-6238-4c10-9c26-37846632f668"))
@transform_df(Output("/johnshiv-142d1e/UK Grid Resilience Monitor/raw/fuelhh"))
def compute(rest_api_source, ctx):
    connection = rest_api_source.get_https_connection()
    base_url = connection.url.rstrip("/")
    client = connection.get_client()

    url = base_url + "/bmrs/api/v1/datasets/FUELHH"
    params = {
        "settlementDateFrom": "2026-12-01",
        "settlementDateTo": "2026-12-01",
        "format": "json",
    }

    response = client.get(url, params=params, headers={"accept": "application/json"})
    response.raise_for_status()

    rows = response.json().get("data", [])
    for row in rows:
        row["generation"] = float(row["generation"]) if row.get("generation") is not None else None

    return ctx.spark_session.createDataFrame(rows, schema=SCHEMA)
