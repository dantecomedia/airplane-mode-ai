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

## Low-bit versions (`low-bit/` folder, experimental)

Smaller files for phones with less storage or RAM. **They aren't a speed upgrade:** 2-bit weights take more arithmetic
to unpack. On an ARM64 Android emulator (6 threads, no speculative decoding), the 2-bit mobile file wrote 42.5 tok/s
against 47.4 for the 4-bit `B-mobile-mix`, and read prompts at 69 tok/s against 174. On real phones, which have less
memory bandwidth, the smaller files may write a little faster, but prompt reading stays slower. That hasn't been measured on a phone yet.

| File | Size | Wikitext-2 PPL | vs. bf16 | Notes |
|---|---|---|---|---|
| `low-bit/qwen3.5-4b-3bit-iq3_xxs.gguf` | 2.00 GB | **10.58** | +13% | Best quality below 4-bit |
| `low-bit/qwen3.5-4b-2bit-mobile.gguf` | 1.94 GB | 11.14 | +19% | Q2_K body; Q4_0 LM head and attention/state outputs; Q8_0 DeltaNet gates and MTP head |
| `low-bit/qwen3.5-4b-2bit-q2_k.gguf` | 2.02 GB | 11.24 | +20% | Standard Q2_K |
| `low-bit/qwen3.5-4b-2bit-iq2_m.gguf` | 1.84 GB | 11.57 | +23% | Smallest usable 2-bit |
| `low-bit/qwen3.5-4b-1bit-iq1_m-experimental.gguf` | 1.54 GB | 26.68 | +184% | **Research only.** Fluent but often wrong |

Pure 1-bit (`Q1_0`, 1.06 GB) was also tested and isn't published: its perplexity was 651,903, which means unusable
output. Post-training quantization can't take a model that was trained in 16-bit down to 1 bit; that needs
quantization-aware training, as BitNet does.

All low-bit files use the same importance matrix (MTP layers included) and keep the MTP head for `--spec-type draft-mtp`.
Checksums are in `low-bit/SHA256SUMS`.

## Why these choices
- Decoding on a phone is limited by memory bandwidth. Q4_0, Q4_K, Q6_K and Q8_0 all get repacked by llama.cpp into
  i8mm/dotprod-friendly layouts at load time.
- Qwen3.5's 248K-token vocabulary makes the tied embedding/LM head about 16% of all weights, and it's read in full every
  token. Its precision is the main speed/quality lever between A and B.
- MTP drafting gets more than one token out of each pass over the weights, which is the only way past the bandwidth
  ceiling.

Speeds on specific phones are not published here yet; they will be added once measured.

License: Apache-2.0, the same as the base model.
