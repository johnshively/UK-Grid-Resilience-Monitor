import time


def fetch(client, base_url, endpoint, params, max_retries=3):
    """Call any Elexon BMRS dataset endpoint and return its 'data' rows."""
    url = base_url.rstrip("/") + f"/bmrs/api/v1/datasets/{endpoint}"
    params = {**params, "format": "json"}
    for attempt in range(max_retries):
        response = client.get(url, params=params, headers={"accept": "application/json"})
        if response.status_code == 429:
            time.sleep(2 ** attempt)
            continue
        response.raise_for_status()
        return response.json().get("data", [])
    response.raise_for_status()
    return []