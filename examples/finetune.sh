#!/bin/bash
# Fine-tune a pretrained mRNA-GPT model on property-specific data.
#
# Fine-tuning starts from a pretrained checkpoint (via init_ckpt in the config)
# and continues training on a subset of sequences with high experimentally
# measured values for the target property.
#
# The fine-tuning data must be prepared first using finetune/prepare_sft_data.py.
#
# Usage:
#   bash examples/finetune.sh stability_sft

set -euo pipefail

TASK="${1:-stability_sft}"
CONFIG="configs/${TASK}.yaml"

if [ ! -f "$CONFIG" ]; then
    echo "Error: Config file not found: $CONFIG"
    echo "Available configs:"
    ls configs/*sft*.yaml
    exit 1
fi

python -m mrnagpt.train \
    --config "$CONFIG" \
    --override \
        data_dir=finetune/data \
        out_dir="runs/${TASK}"
