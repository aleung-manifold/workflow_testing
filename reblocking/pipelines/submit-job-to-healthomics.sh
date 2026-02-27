#!/bin/sh
# Submit BamQuery WDL to AWS HealthOmics. Set NAME, WDL, INPUT, OUTPUT_URI to override defaults.

set -e
DIR="$(cd "$(dirname "$0")" && pwd)"

NAME="bamquery_test1"
WDL="/home/jovyan/workbench/bamquery/WDL/BamQuery.wdl"
INPUT="/home/jovyan/workbench/bamquery/WDL/inputs_HealthOmics.json"
OUTPUT_URI="s3://manifold-ai-sc-broad-prod-platform-storage/research/projects/98/users/amy/outputs/bamquery/"
CACHE_ID="7050673"

omics "${WDL}" --name "${NAME}" --input "${INPUT}" --output-uri "${OUTPUT_URI}" --language WDL \
--cache-id ${CACHE_ID} \
--cache-behavior CACHE_ALWAYS