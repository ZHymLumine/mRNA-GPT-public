#!/bin/bash
# De novo (unconstrained) mRNA coding sequence generation.
#
# Generates novel coding sequences from the pretrained model without
# constraining the output to any target protein. Useful for characterising
# what the model learned about its training domain.
#
# Usage:
#   bash examples/generate_denovo.sh

set -euo pipefail

MODEL_DIR="mRNA-GPT-bacteria"   # downloaded HF model directory
OUT_DIR="output"

mkdir -p "$OUT_DIR"

if [ ! -d "$MODEL_DIR" ]; then
    echo "Downloading model from Hugging Face..."
    pip install huggingface_hub safetensors -q
    huggingface-cli download ZYMScott/mRNA-GPT-bacteria \
        --local-dir "$MODEL_DIR"
fi

python -m mrnagpt.generate \
    --ckpt "$MODEL_DIR" \
    --n 100 \
    --temperature 1.0 \
    --max-codons 2044 \
    --out "$OUT_DIR/denovo_sequences.fasta" \
    --report "$OUT_DIR/denovo_report.md" \
    --device cuda

echo ""
echo "Generated sequences written to $OUT_DIR/denovo_sequences.fasta"
