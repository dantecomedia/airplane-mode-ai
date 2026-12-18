#!/data/data/com.termux/files/usr/bin/bash
# Step 2 (runs ON THE PHONE inside Termux, installed from F-Droid or GitHub, not the Play Store).
# Builds llama.cpp natively for the Snapdragon 8 Elite Gen 5 (Oryon v3 cores: i8mm + dotprod + SME)
# with KleidiAI kernels. Copy the GGUFs to the phone's Download/qwen folder first (USB or Quick Share).
set -euo pipefail

termux-setup-storage || true          # grants ~/storage/shared -> /sdcard
pkg update -y
pkg install -y git cmake clang ninja curl

cd ~
[ -d llama.cpp ] || git clone --depth 1 https://github.com/ggml-org/llama.cpp
cd llama.cpp
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DGGML_NATIVE=ON -DGGML_CPU_KLEIDIAI=ON -DGGML_OPENMP=OFF -DLLAMA_CURL=OFF
cmake --build build -j 8 --target llama-server llama-bench llama-cli

mkdir -p ~/models
# Copy from shared storage into app-private storage: it loads faster and the OS can't evict it.
cp -v ~/storage/shared/Download/qwen/*.gguf ~/models/ 2>/dev/null || \
  echo "Put the .gguf files in the phone's Download/qwen folder, then re-run this line."
ls -lh ~/models
