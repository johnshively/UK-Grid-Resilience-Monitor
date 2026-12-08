from transforms.api import transform_df, Output
from transforms.external.systems import external_systems, Source

@external_systems(
    rest_api_source=Source("ri.magritte..source.a3dd86ce-6238-4c10-9c26-37846632f668")
)
@transform_df(
    Output("/johnshiv-142d1e/UK Grid Resilience Monitor/Dataset")
)
def compute(rest_api_source, ctx):
    url = rest_api_source.get_https_connection().url + "/secretPlants"
    auth_token = rest_api_source.get_secret("additionalSecretSecret")
    # client is a pre-configured Session object from Python `requests` library.
    client = rest_api_source.get_https_connection().get_client()

    headers = {
    "Authorization" : auth_token
    }
    response = client.get(url, headers=headers)
    response.raise_for_status()
    json_content = response.json()

    # the data fetched and parsed from the external system are written to the output dataset
    return ctx.spark_session.createDataFrame(json_content)