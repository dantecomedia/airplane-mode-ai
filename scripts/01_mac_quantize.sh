#!/usr/bin/env bash
# Step 1 (runs on the Mac): download Qwen3.5-4B, convert to GGUF with its MTP head
# kept, build an importance matrix, and produce three phone-tuned quantizations.
#
#   A  q4_0-speed   : everything Q4_0 (fastest ARM kernels, incl. the 636M-param tied LM head)
#   B  mobile-mix   : Q4_0 body + Q8_0 on small precision-sensitive tensors + Q6_K LM head
#   C  q4_k_m-ref   : standard Q4_K_M, the quality reference (~2.6 GB, the usual download)
#
# All three use repack-friendly types (Q4_0 / Q4_K / Q6_K / Q8_0), so llama.cpp
# re-lays them out for the Snapdragon's i8mm/dotprod kernels at load time.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$ROOT/work"
OUT="$ROOT/models"
LCPP="$WORK/llama.cpp"
HF_REPO="${HF_REPO:-Qwen/Qwen3.5-4B}"
NAME="$(basename "$HF_REPO")"; LNAME="$(echo "$NAME" | tr A-Z a-z)"
mkdir -p "$WORK" "$OUT"

# --- tools -------------------------------------------------------------------
command -v cmake >/dev/null || brew install cmake
if [ ! -d "$LCPP" ]; then
  git clone --depth 1 https://github.com/ggml-org/llama.cpp "$LCPP"
fi
cmake -S "$LCPP" -B "$LCPP/build" -DCMAKE_BUILD_TYPE=Release -DLLAMA_CURL=OFF >/dev/null
cmake --build "$LCPP/build" -j --target llama-quantize llama-imatrix llama-perplexity llama-cli

python3 -m venv "$WORK/venv"
"$WORK/venv/bin/pip" install -q -r "$LCPP/requirements/requirements-convert_hf_to_gguf.txt" "huggingface_hub[cli]"

# --- download + convert (text model + MTP head; vision tower is not exported) --
"$WORK/venv/bin/hf" download "$HF_REPO" --local-dir "$WORK/hf/$NAME"
BF16="$OUT/${LNAME}-bf16.gguf"
[ -f "$BF16" ] || "$WORK/venv/bin/python" "$LCPP/convert_hf_to_gguf.py" \
  "$WORK/hf/$NAME" --outtype bf16 --outfile "$BF16"

# --- importance matrix (decides which weights keep precision at 4 bits) --------
CAL="$WORK/calibration_datav3.txt"
[ -f "$CAL" ] || curl -sL -o "$CAL" \
  https://gist.githubusercontent.com/bartowski1182/eb213dccb3571f863da82e99418f81e8/raw/calibration_datav3.txt
IMAT="$OUT/${LNAME}.imatrix.gguf"
[ -f "$IMAT" ] || "$LCPP/build/bin/llama-imatrix" -m "$BF16" -f "$CAL" -o "$IMAT" -c 512 -b 512 -ngl 99 --nextn

Q="$LCPP/build/bin/llama-quantize"

# A: pure speed
"$Q" --imatrix "$IMAT" --token-embedding-type q4_0 \
  "$BF16" "$OUT/${LNAME}-A-q4_0-speed.gguf" Q4_0

# B: mobile mix. The linear-attention (Gated DeltaNet) state paths and attention
# outputs are small but carry recurrent state, so they get 8 bits; the FFNs (~57%
# of the weights) stay at Q4_0, where the bandwidth goes.
cat > "$WORK/mobile-mix.txt" <<'EOF'
ssm_out=q8_0
ssm_beta_alpha=q8_0
ssm_alpha=q8_0
ssm_beta=q8_0
attn_output=q8_0
attn_gate=q8_0
nextn=q8_0
EOF
"$Q" --imatrix "$IMAT" --token-embedding-type q6_K --tensor-type-file "$WORK/mobile-mix.txt" \
  "$BF16" "$OUT/${LNAME}-B-mobile-mix.gguf" Q4_0

# C: reference
"$Q" --imatrix "$IMAT" "$BF16" "$OUT/${LNAME}-C-q4_k_m-ref.gguf" Q4_K_M

ls -lh "$OUT"/*.gguf

# --- quality check: perplexity on wikitext (lower is better; compare to bf16) --
WT="$WORK/wiki.test.raw"
if [ ! -f "$WT" ]; then
  curl -sL -o "$WORK/wt.zip" https://huggingface.co/datasets/ggml-org/ci/resolve/main/wikitext-2-raw-v1.zip
  unzip -p "$WORK/wt.zip" wikitext-2-raw/wiki.test.raw > "$WT"
fi
for m in "$BF16" "$OUT"/${LNAME}-[ABC]-*.gguf; do
  printf '%s  ' "$(basename "$m")"
  "$LCPP/build/bin/llama-perplexity" -m "$m" -f "$WT" -c 512 --chunks 64 -ngl 99 2>&1 \
    | grep -o 'Final estimate: PPL = [0-9.]* +/- [0-9.]*' || echo "(failed)"
done | tee "$OUT/perplexity.txt"
