---
license: apache-2.0
base_model: Qwen/Qwen3.5-4B
pipeline_tag: text-generation
tags:
  - gguf
  - llama.cpp
  - mobile
  - android
  - snapdragon
  - speculative-decoding
  - mtp
language:
  - en
---

# Qwen3.5-4B GGUF tuned for phones (with the MTP head kept)

Quantizations of [Qwen/Qwen3.5-4B](https://huggingface.co/Qwen/Qwen3.5-4B), tuned for decode speed on
Arm phones such as Snapdragon 8 Elite / 8 Elite Gen 5 devices. **Every file keeps Qwen's multi-token-prediction
(MTP) head**, so llama.cpp can use self-speculative decoding (`--spec-type draft-mtp`). That gives about 1.6–2.2× faster
generation with identical output and no separate draft model.

| File | Size | Wikitext-2 PPL | vs. bf16 | Notes |
|---|---|---|---|---|
| `qwen3.5-4b-B-mobile-mix.gguf` | 2.7 GB | **9.467** | +0.9% | **Recommended.** Q4_0 body, Q8_0 on the Gated-DeltaNet state paths, attention output and MTP head, Q6_K tied LM head |
| `qwen3.5-4b-C-q4_k_m-ref.gguf` | 2.7 GB | 9.511 | +1.4% | Standard Q4_K_M with imatrix (reference) |
| `qwen3.5-4b-A-q4_0-speed.gguf` | 2.3 GB | 9.704 | +3.4% | All Q4_0 including the 636M-param tied LM head; fewest bytes per token |

bf16 baseline: PPL 9.384 (64 chunks × 512 tokens). All files use an importance matrix from
bartowski's `calibration_datav3`, with MTP layers included (`llama-imatrix --nextn`).

## Run

```bash
llama-server -m qwen3.5-4b-B-mobile-mix.gguf -t 6 -c 8192 -fa on -ctk q8_0 -ctv q8_0 --jinja \
  --spec-type draft-mtp --spec-draft-n-max 3 --reasoning off
```

The Android app that bundles all of this is at
[github.com/dantecomedia/airplane-mode-ai](https://github.com/dantecomedia/airplane-mode-ai) (Airplane Mode AI).

## Why these choices
- Decoding on a phone is limited by memory bandwidth. Q4_0, Q4_K, Q6_K and Q8_0 all get repacked by llama.cpp into
  i8mm/dotprod-friendly layouts at load time.
- Qwen3.5's 248K-token vocabulary makes the tied embedding/LM head about 16% of all weights, and it's read in full every
  token. Its precision is the main speed/quality lever between A and B.
- MTP drafting gets more than one token out of each pass over the weights, which is the only way past the bandwidth
  ceiling.

Speeds on specific phones are not published here yet; they will be added once measured.

License: Apache-2.0, the same as the base model.
