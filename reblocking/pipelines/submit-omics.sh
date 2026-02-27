#!/bin/sh

#aws omics create-run-cache --cache-s3-location s3://manifold-ai-sc-manifold-stage-platform-storage/research/projects/11549/reblock/cache/ --name "reblock-cache"

NAME="batch_reblock_1"
WDL="/home/jovyan/workbench/synthetic_bge_data/wdl/pipelines/BatchReblockGVCFs.wdl"
INPUT="/home/jovyan/workbench/synthetic_bge_data/wdl/pipelines/BatchReblockGVCFs_inputs.json"
OUTPUT_URI="s3://manifold-ai-sc-manifold-stage-platform-storage/research/projects/11549/reblock/outputs/batch_reblock_outputs/"
CACHE_ID="8552062"

omics "${WDL}" --name "${NAME}" --input "${INPUT}" --output-uri "${OUTPUT_URI}" --language WDL --cache-id ${CACHE_ID} --cache-behavior CACHE_ALWAYS

# NAME="reblock"
# WDL="/home/jovyan/workbench/synthetic_bge_data/wdl/pipelines/ReblockGVCF.wdl"
# INPUT="/home/jovyan/workbench/synthetic_bge_data/wdl/pipelines/ReblockGVCF_inputs.json"
# OUTPUT_URI="s3://manifold-ai-sc-manifold-stage-platform-storage/research/projects/11549/reblock/outputs/batch_reblock_outputs/"
# CACHE_ID="8552062"

# omics "${WDL}" --name "${NAME}" --input "${INPUT}" --output-uri "${OUTPUT_URI}" --language WDL --cache-id ${CACHE_ID} --cache-behavior CACHE_ALWAYS