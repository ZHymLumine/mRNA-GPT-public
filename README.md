# mRNA-GPT

A 302M-parameter GPT-2-style decoder-only Transformer for mRNA coding sequence design and generation, operating at **codon-level** tokenization (each token = one codon = one amino acid position).

mRNA-GPT is pretrained on domain-specific coding sequences from NCBI RefSeq (bacteria, eukaryote, archaea) and can be fine-tuned on experimentally measured properties (mRNA stability, protein expression levels) to generate optimised coding sequences.

## Key Features

- **Protein-constrained decoding**: generates synonymous coding sequences that exactly preserve the target amino acid sequence, guided by learned codon usage patterns
- **De novo generation**: unconstrained sampling of novel coding sequences from the pretrained model
- **Domain-specific pretraining**: three pretrained models covering bacteria (~78M CDSs), eukaryote (~92M CDSs), and archaea (~2.1M CDSs)
- **Property-specific fine-tuning**: fine-tuned checkpoints for mRNA stability, bacterial protein expression, and fungal transcript expression
- **Codon-level tokenization**: 68-token vocabulary (4 special tokens + 64 RNA codons), 2048-codon context window
- **Homology-aware data splitting**: MMseqs2 clustering at 50% sequence identity ensures no data leakage between train/validation

## Pretrained Models

All models are available on Hugging Face:

| Model | Domain / Property | HuggingFace |
|-------|-------------------|-------------|
| mRNA-GPT-bacteria | Bacterial CDS pretraining | [ZYMScott/mRNA-GPT-bacteria](https://huggingface.co/ZYMScott/mRNA-GPT-bacteria) |
| mRNA-GPT-eukaryote | Eukaryotic CDS pretraining | [ZYMScott/mRNA-GPT-eukaryote](https://huggingface.co/ZYMScott/mRNA-GPT-eukaryote) |
| mRNA-GPT-archaea | Archaeal CDS pretraining | [ZYMScott/mRNA-GPT-archaea](https://huggingface.co/ZYMScott/mRNA-GPT-archaea) |
| mRNA-GPT-stability | mRNA stability (fine-tuned) | [ZYMScott/mRNA-GPT-stability](https://huggingface.co/ZYMScott/mRNA-GPT-stability) |
| mRNA-GPT-bacterial-expression | Bacterial protein expression (fine-tuned) | [ZYMScott/mRNA-GPT-bacterial-expression](https://huggingface.co/ZYMScott/mRNA-GPT-bacterial-expression) |
| mRNA-GPT-fungal-expression | Fungal transcript expression (fine-tuned) | [ZYMScott/mRNA-GPT-fungal-expression](https://huggingface.co/ZYMScott/mRNA-GPT-fungal-expression) |

## Installation

```bash
git clone https://github.com/ZHymLumine/mRNA-GPT-public.git
cd mRNA-GPT-public
pip install -r requirements.txt
```

**Requirements**: Python >= 3.10, PyTorch >= 2.1.0, CUDA-capable GPU recommended.

## Quick Start

### 1. Download a model

```bash
pip install huggingface_hub
huggingface-cli download ZYMScott/mRNA-GPT-bacterial-expression --local-dir mRNA-GPT-bacterial-expression
```

### 2. Protein-constrained CDS design (CLI)

Design coding sequences for target proteins. The output is guaranteed to translate back to the exact input amino acid sequence.

```bash
python -m mrnagpt.generate \
    --ckpt mRNA-GPT-bacterial-expression \
    --proteins examples/example_proteins.fasta \
    --temperature 0.8 \
    --top-p 0.95 \
    --n 8 \
    --out output/designs.fasta \
    --device cuda
```

### 3. De novo generation (CLI)

Generate novel coding sequences without protein constraints:

```bash
python -m mrnagpt.generate \
    --ckpt mRNA-GPT-bacteria \
    --n 100 \
    --temperature 1.0 \
    --max-codons 2044 \
    --out output/denovo.fasta \
    --device cuda
```

### 4. Python API

```python
from mrnagpt.generate import load_model, constrained_sample, sample

model, vocab, device = load_model("mRNA-GPT-bacterial-expression", device="cuda")

# Protein-constrained design
protein = "MSKGEELFTGVVPILVELDGDVNGHKFSVSGEGEGDATYGKLTLK"
cds_tokens = constrained_sample(
    model, vocab, protein,
    temperature=0.8, top_p=0.95, device=device,
)
cds_sequence = "".join(vocab.id_to_token[t] for t in cds_tokens)
print(cds_sequence)

# De novo generation
tokens = sample(
    model, vocab,
    temperature=1.0, max_codons=2044, device=device,
)
```

## Model Architecture

mRNA-GPT is a GPT-2-style decoder-only Transformer with the following specifications:

| Parameter | Value |
|-----------|-------|
| Parameters | 302M |
| Layers | 24 |
| Attention heads | 16 |
| Hidden dimension | 1024 |
| Context window | 2048 codons |
| Positional encoding | RoPE (Rotary Position Embedding) |
| Vocabulary | 68 tokens (4 special + 64 codons) |
| Activation | GELU |
| Normalisation | Pre-LayerNorm |
| Precision | bfloat16 |

The 4 special tokens are: `[PAD]` (0), `[UNK]` (1), `[BOS]` (2), `[EOS]` (3). The 64 codon tokens cover all codons in the RNA alphabet (A, C, G, U).

## Data Preparation

Pretraining data is derived from NCBI RefSeq coding sequences. Because the full dataset is very large, we provide the processing pipeline rather than the data itself.

### Pipeline overview

```
NCBI RefSeq CDS download
        │
        ▼
  01_extract_cds.py          Filter & deduplicate CDS
        │
        ▼
  02_cluster (MMseqs2)       Cluster at 50% sequence identity
        │
        ▼
  03_split_by_cluster.py     90/10 train/val split (whole clusters)
        │
        ▼
  04_write_codon_txt.py      Convert to space-delimited codon text
        │
        ▼
  05_save_lmdb_presplit.py   Pack into LMDB for training
```

### Step-by-step instructions

**1. Download RefSeq CDS data**

Download `*_cds_from_genomic.fna.gz` files from [NCBI RefSeq](https://ftp.ncbi.nlm.nih.gov/refseq/) for the target domain (e.g., `bacteria/`, `vertebrate_mammalian/`, `archaea/`).

**2. Extract and filter coding sequences**

```bash
python scripts/01_extract_cds.py \
    --input-dir /path/to/refseq_cds/ \
    --output data/bacteria/all_cds.fasta \
    --workers 16
```

This filters for valid CDS (ACGT only, length divisible by 3, max 2044 codons) and deduplicates by sequence hash.

**3. Cluster sequences with MMseqs2**

```bash
mmseqs easy-cluster \
    data/bacteria/all_cds.fasta \
    data/bacteria/mmseqs_cluster \
    data/bacteria/tmp \
    --min-seq-id 0.5 -c 0.8 --cluster-mode 1
```

**4. Split by cluster**

```bash
python scripts/03_split_by_cluster.py \
    --fasta data/bacteria/all_cds.fasta \
    --clusters data/bacteria/mmseqs_cluster_cluster.tsv \
    --out-dir data/bacteria \
    --val-frac 0.1
```

Assigns whole clusters to train or validation, ensuring no homologous sequences leak across splits.

**5. Write codon text**

```bash
python scripts/04_write_codon_txt.py \
    --fasta data/bacteria/train.fasta \
    --out data/bacteria/train_codon.txt

python scripts/04_write_codon_txt.py \
    --fasta data/bacteria/val.fasta \
    --out data/bacteria/val_codon.txt
```

Converts DNA to RNA (T→U) and writes space-delimited codons, one sequence per line.

**6. Build LMDB**

```bash
python scripts/05_save_lmdb_presplit.py \
    --train data/bacteria/train_codon.txt \
    --val data/bacteria/val_codon.txt \
    --out-dir data/bacteria
```

## Training

### Pretraining

```bash
# Single GPU
python -m mrnagpt.train \
    --config configs/bacteria.yaml \
    --override data_dir=data/bacteria out_dir=runs/bacteria

# Multi-GPU (e.g. 4 GPUs)
torchrun --nproc_per_node=4 -m mrnagpt.train \
    --config configs/bacteria.yaml \
    --override data_dir=data/bacteria out_dir=runs/bacteria
```

Domain-specific configs are provided in `configs/` (bacteria, eukaryote, archaea). The base config (`configs/base.yaml`) defines shared hyperparameters: cosine LR schedule, 32768 token budget per micro-batch, bfloat16, `torch.compile`.

### Fine-tuning

Fine-tuning starts from a pretrained checkpoint (`init_ckpt` in the config) and trains on a subset of sequences with high experimentally measured values for the target property.

**1. Prepare fine-tuning data**

```bash
python finetune/prepare_sft_data.py \
    --property-csv data/stability_scores.csv \
    --fasta data/bacteria/all_cds.fasta \
    --clusters data/bacteria/mmseqs_cluster_cluster.tsv \
    --out-dir finetune/data \
    --top-quantile 0.25
```

**2. Run fine-tuning**

```bash
python -m mrnagpt.train \
    --config configs/stability_sft.yaml \
    --override data_dir=finetune/data out_dir=runs/stability_sft
```

Fine-tuning configs include early stopping, dropout, and lower learning rates. See `configs/*_sft.yaml`.

### Export to Hugging Face format

```bash
python tools/export_for_hf.py \
    --ckpt runs/bacteria/model_best.pt \
    --out-dir mRNA-GPT-bacteria-hf
```

Exports to safetensors format with `config.json` and `vocab.txt`.

## Repository Structure

```
mRNA-GPT/
├── mrnagpt/                    # Core library
│   ├── model.py                # GPT model architecture (RoPE, FlashAttention)
│   ├── vocab.py                # Codon vocabulary & genetic code table
│   ├── train.py                # Training loop (DDP, compile, cosine/WSD schedule)
│   ├── generate.py             # Inference: constrained & de novo sampling
│   ├── data.py                 # LMDB dataset with length-bucketed batching
│   ├── config.py               # YAML config loading with CLI overrides
│   ├── evaluate.py             # Evaluation pass
│   ├── checkpoint.py           # Atomic checkpoint save/load
│   ├── distributed.py          # DDP utilities
│   ├── logging_utils.py        # JSONL + CSV metric logging
│   └── vocab.txt               # Token vocabulary (68 tokens)
├── configs/                    # Training configurations
│   ├── base.yaml               # Shared hyperparameters
│   ├── bacteria.yaml           # Bacteria pretraining
│   ├── eukaryote.yaml          # Eukaryote pretraining
│   ├── archaea.yaml            # Archaea pretraining
│   ├── stability_sft.yaml      # mRNA stability fine-tuning
│   ├── expression_sft.yaml     # Bacterial expression fine-tuning
│   └── fungal_sft.yaml         # Fungal expression fine-tuning
├── scripts/                    # Data processing pipeline
│   ├── 01_extract_cds.py       # CDS extraction & deduplication
│   ├── 03_split_by_cluster.py  # Homology-aware train/val split
│   ├── 04_write_codon_txt.py   # Codon text conversion
│   ├── 05_save_lmdb_presplit.py # LMDB packing
│   └── run_domain.sh           # End-to-end pipeline script
├── finetune/                   # Fine-tuning data preparation
│   ├── prepare_sft_data.py     # Property-based SFT data selection
│   ├── prepare_property_split.py
│   └── codon_profile.py        # Codon usage analysis
├── tools/                      # Utilities
│   ├── export_for_hf.py        # Export to HuggingFace format
│   └── build_lengths.py        # Precompute sequence lengths
├── tests/                      # Unit tests
├── examples/                   # Example scripts
│   ├── design_coding_sequence.sh
│   ├── generate_denovo.sh
│   ├── pretrain.sh
│   ├── finetune.sh
│   └── example_proteins.fasta
├── requirements.txt
├── LICENSE
└── README.md
```

## Citation

If you use mRNA-GPT in your research, please cite:

```bibtex
@article{bian2025large,
  title={Large generative mRNA language foundation model for efficient coding sequence generation and design with mRNA-GPT},
  author={Bian, Bian and Zhang, Yiming and Li, Hongmin and Zhong, Jiuzhou and Saito, Yutaka},
  journal={bioRxiv},
  pages={2025--12},
  year={2025},
  publisher={Cold Spring Harbor Laboratory}
}
```

## License

This project is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
