#!/bin/bash
# Pretrain mRNA-GPT on domain-specific coding sequences.
#
# This script shows how to launch pretraining. The data must be prepared
# first using the scripts in scripts/ (see Data Preparation in README.md).
#
# Single-GPU:
#   bash examples/pretrain.sh
#
# Multi-GPU (e.g. 4 GPUs):
#   torchrun --nproc_per_node=4 -m mrnagpt.train \
#       --config configs/bacteria.yaml \
#       --override data_dir=data/bacteria out_dir=runs/bacteria

set -euo pipefail

DOMAIN="${1:-bacteria}"
DATA_DIR="data/${DOMAIN}"
OUT_DIR="runs/${DOMAIN}"

if [ ! -f "$DATA_DIR/train_codon.lmdb" ]; then
    echo "Error: Training data not found at $DATA_DIR/train_codon.lmdb"
    echo "Please run the data preparation pipeline first (see README.md)."
    exit 1
fi

python -m mrnagpt.train \
    --config "configs/${DOMAIN}.yaml" \
    --override \
        data_dir="$DATA_DIR" \
        out_dir="$OUT_DIR"
