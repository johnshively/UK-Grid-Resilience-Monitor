# UK Grid Resilience Monitor

A Palantir Foundry project that brings together public data on Britain's electricity system: what is generating, how stable the grid frequency is and, next, which units are reported as unavailable.

The data comes from Elexon's Balancing Mechanism Reporting Service (BMRS). It is pulled from an external API by a Python transforms repository and stored as raw Foundry datasets.

## Status

| Component | State |
| --- | --- |
| Raw ingestion: `FUELHH`, `FUELINST`, `FREQ` | Built |
| Raw ingestion: `REMIT` outage notices | Planned |

## Data sources

| Dataset | What it contains | Why it matters here |
| --- | --- | --- |
| `FUELHH` | Generation by fuel type, per half-hour settlement period | Shows how the generation mix changes over time |
| `FUELINST` | Near-real-time generation by fuel type, at five-minute resolution | Shows short-term swings that half-hourly data smooths out |
| `FREQ` | System frequency in Hz | Shows how well supply and demand are balanced; the nominal value is 50 Hz |
| `REMIT` (planned) | Market notices of planned and unplanned unavailability | Helps link changes in generation or frequency to specific outages |

## How it works

```text
Elexon BMRS API
      |
      v
Python transforms (external API calls from Foundry)
      |
      v
Raw datasets: FUELHH, FUELINST, FREQ   (REMIT planned)
```

## Running it

You need access to the Foundry project and permission to build its datasets. The transforms call an external API, so the repository also needs an approved egress route to Elexon.

1. Open the Python transforms repository in Foundry.
2. Check that its external access configuration allows calls to the Elexon API.
3. Build the raw datasets.
4. Open each dataset and check that the latest timestamps and row counts look right.

## Limitations

- **Great Britain only.** BMRS does not cover Northern Ireland, which is part of the all-island Irish electricity market, despite "UK" in the project name.
- **Different time resolutions.** The datasets must be aligned to a common interval before they are joined or compared.
- **Correlation is not cause.** An outage notice that coincides with a frequency dip does not show that the outage caused it.
- **Not for operational use.** This is a personal project, not a source for grid operation or trading decisions.

## Next step

Ingest REMIT outage notices alongside the existing datasets. Notices can be revised, so the pipeline will need to distinguish the latest version from earlier ones.

## Data attribution

Contains BMRS data © Elexon Limited copyright and database right. Use of the data is subject to Elexon's BMRS data licence terms.

## Author

John Shively ([GitHub](https://github.com/johnshively))
