#!/data/data/com.termux/files/usr/bin/bash
# Step 4 (on the phone): daily driver. Starts a local, offline chat server with a web UI.
# Open http://127.0.0.1:8080 in Chrome on the phone. Any OpenAI-compatible app can also use it.
#   MODEL : pick the winner from 03_phone_bench.sh (default: mobile-mix)
#   THINK : off = fast direct answers, on = Qwen's reasoning mode (slower, smarter)
MODEL=${MODEL:-~/models/qwen3.5-4b-B-mobile-mix.gguf}
THINK=${THINK:-off}
THREADS=${THREADS:-6}
DRAFT=${DRAFT:-3}

termux-wake-lock 2>/dev/null || true   # keep running when the screen is off
exec ~/llama.cpp/build/bin/llama-server \
  -m "$MODEL" -t "$THREADS" -c 16384 -fa on -ctk q8_0 -ctv q8_0 \
  --spec-type draft-mtp --spec-draft-n-max "$DRAFT" \
  --jinja --reasoning "$THINK" --mlock \
  --host 127.0.0.1 --port 8080
