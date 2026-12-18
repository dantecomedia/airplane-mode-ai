#!/usr/bin/env bash
# Server-side version of 01_mac_quantize.sh. Fully self-contained in $BASE:
#   - no apt/sudo, no system packages, no services, no listening ports
#   - CPU only (GPU is left to the live impact-api), capped threads
#   - run it under: nice -n 19 ionice -c3   (see launcher)
# Remove everything later with:  rm -rf "$BASE"
set -euo pipefail

BASE="${BASE:-$HOME/airplane-mode-ai}"
HF_REPO="${HF_REPO:-Qwen/Qwen3.5-4B}"
NAME="$(basename "$HF_REPO")"; LNAME="$(echo "$NAME" | tr A-Z a-z)"
THREADS="${THREADS:-48}"

export HOME_CACHE="$BASE/cache"
export HF_HOME="$BASE/cache/hf" UV_CACHE_DIR="$BASE/cache/uv" PIP_CACHE_DIR="$BASE/cache/pip"
export XDG_CACHE_HOME="$BASE/cache" CUDA_VISIBLE_DEVICES=""
mkdir -p "$BASE"/{bin,cache,hf,models,logs}
cd "$BASE"
step() { echo; echo "=== [$(date '+%H:%M:%S')] $* ==="; }

step "tools: uv + private venv (cmake, ninja, converter deps)"
if [ ! -x bin/uv ]; then
  curl -sL https://github.com/astral-sh/uv/releases/latest/download/uv-x86_64-unknown-linux-gnu.tar.gz \
    | tar xz -C bin --strip-components=1
fi
[ -d llama.cpp ] || git clone --depth 1 https://github.com/ggml-org/llama.cpp
[ -d venv ] || bin/uv venv -q -p 3.12 venv
bin/uv pip install -q -p venv/bin/python cmake ninja "huggingface_hub[cli]" \
  -r llama.cpp/requirements/requirements-convert_hf_to_gguf.txt \
  --extra-index-url https://download.pytorch.org/whl/cpu --index-strategy unsafe-best-match
export PATH="$BASE/venv/bin:$PATH"

step "build llama.cpp (CPU only)"
cmake -S llama.cpp -B llama.cpp/build -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DGGML_CUDA=OFF -DLLAMA_CURL=OFF -DLLAMA_BUILD_TESTS=OFF >/dev/null
cmake --build llama.cpp/build -j "$THREADS" \
  --target llama-quantize llama-imatrix llama-perplexity
B="$BASE/llama.cpp/build/bin"

step "download $HF_REPO"
hf download "$HF_REPO" --local-dir "hf/$NAME"

step "convert to bf16 GGUF (text model + MTP head)"
BF16="models/${LNAME}-bf16.gguf"
[ -f "$BF16" ] || python llama.cpp/convert_hf_to_gguf.py "hf/$NAME" --outtype bf16 --outfile "$BF16"

step "importance matrix"
CAL=cache/calibration_datav3.txt
[ -f "$CAL" ] || curl -sL -o "$CAL" \
  https://gist.githubusercontent.com/bartowski1182/eb213dccb3571f863da82e99418f81e8/raw/calibration_datav3.txt
IMAT="models/${LNAME}.imatrix.gguf"
[ -f "$IMAT" ] || "$B/llama-imatrix" -m "$BF16" -f "$CAL" -o "$IMAT" -c 512 -b 512 -t "$THREADS" --nextn

step "quantize A / B / C"
Q="$B/llama-quantize"
"$Q" --imatrix "$IMAT" --token-embedding-type q4_0 \
  "$BF16" "models/${LNAME}-A-q4_0-speed.gguf" Q4_0 "$THREADS"
cat > cache/mobile-mix.txt <<'EOF'
ssm_out=q8_0
ssm_beta_alpha=q8_0
ssm_alpha=q8_0
ssm_beta=q8_0
attn_output=q8_0
attn_gate=q8_0
nextn=q8_0
EOF
"$Q" --imatrix "$IMAT" --token-embedding-type q6_K --tensor-type-file cache/mobile-mix.txt \
  "$BF16" "models/${LNAME}-B-mobile-mix.gguf" Q4_0 "$THREADS"
"$Q" --imatrix "$IMAT" "$BF16" "models/${LNAME}-C-q4_k_m-ref.gguf" Q4_K_M "$THREADS"
ls -lh models/

step "perplexity (wikitext-2, 64 x 512 tokens; lower = better)"
WT=cache/wiki.test.raw
if [ ! -f "$WT" ]; then
  curl -sL -o cache/wt.zip https://huggingface.co/datasets/ggml-org/ci/resolve/main/wikitext-2-raw-v1.zip
  python -c "import zipfile;open('$WT','wb').write(zipfile.ZipFile('cache/wt.zip').read('wikitext-2-raw/wiki.test.raw'))"
fi
: > models/perplexity.txt
for m in "$BF16" models/${LNAME}-[ABC]-*.gguf; do
  r=$("$B/llama-perplexity" -m "$m" -f "$WT" -c 512 --chunks 64 -t "$THREADS" 2>&1 \
      | grep -o 'Final estimate: PPL = [0-9.]* +/- [0-9.]*' || echo FAILED)
  printf '%-40s %s\n' "$(basename "$m")" "$r" | tee -a models/perplexity.txt
done
( cd models && sha256sum ${LNAME}-[ABC]-*.gguf > SHA256SUMS )
step "DONE"
