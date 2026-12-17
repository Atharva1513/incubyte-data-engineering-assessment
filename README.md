# SkyPoints – Data Engineering Assessment

## Project Overview

This project provides an ETL solution for the SkyPoints global airline loyalty program as part of the Incubyte Data Craftsperson technical assessment.

## Technologies

- Snowflake SQL
- Python (proposed for ingestion)
- JSON
- Git and GitHub

## Solution Features

- Raw and staging table creation
- Age calculation from date of birth
- Stale member identification
- Country-specific member distribution
- Latest record wins transformation
- Member deduplication
- JSON redemption feed flattening
- Data quality and validation checks

## Repository Files

- `Incubyte_Solution.sql` – Snowflake SQL implementation.
- `Incubyte_Assessment_Solution.pdf` – Technical design and solution documentation.

## Scalability

The proposed architecture uses bulk ingestion, incremental processing and Snowflake's distributed processing capabilities.

## Design Decisions

- Member ID is treated as the business key.
- Country codes are normalized.
- Invalid records should be quarantined.
- Latest member records require reliable source timestamps.

## AI Usage

ChatGPT was used to assist with solution design, SQL generation and technical documentation.

## Validation Status

The initial solution is based on the assessment specification. Execution in Snowflake and validation against the supplied datasets are pending.

## Author

Atharva Akole
