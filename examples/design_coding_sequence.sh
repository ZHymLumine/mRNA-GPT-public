#!/bin/bash
# Design coding sequences for target proteins using a fine-tuned model.
#
# This script generates synonymous CDS designs that preserve the target
# amino acid sequence exactly (guaranteed by constrained decoding).
#
# Usage:
#   bash examples/design_coding_sequence.sh

set -euo pipefail

MODEL_DIR="mRNA-GPT-bacterial-expression"   # downloaded HF model directory
PROTEINS="examples/example_proteins.fasta"
OUT_DIR="output"

mkdir -p "$OUT_DIR"

# Download the model if not already present
if [ ! -d "$MODEL_DIR" ]; then
    echo "Downloading model from Hugging Face..."
    pip install huggingface_hub safetensors -q
    huggingface-cli download ZYMScott/mRNA-GPT-bacterial-expression \
        --local-dir "$MODEL_DIR"
fi

# Generate 8 designs per target protein
python -m mrnagpt.generate \
    --ckpt "$MODEL_DIR" \
    --proteins "$PROTEINS" \
    --temperature 0.8 \
    --top-p 0.95 \
    --n 8 \
    --out "$OUT_DIR/designs.fasta" \
    --report "$OUT_DIR/designs_report.md" \
    --device cuda

echo ""
echo "Designs written to $OUT_DIR/designs.fasta"
echo "Report written to $OUT_DIR/designs_report.md"
