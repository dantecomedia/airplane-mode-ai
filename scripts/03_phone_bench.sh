#!/data/data/com.termux/files/usr/bin/bash
# Step 3 (on the phone): find the fastest model and thread count, then measure what
# MTP speculative decoding adds. Plug in the charger and set the phone to "Performance"
# mode. Let it cool between runs, because Fold phones throttle hard after ~60 s of full load.
set -uo pipefail
BIN=~/llama.cpp/build/bin
LOG=~/models/bench-$(date +%Y%m%d-%H%M).txt

echo "== 1. raw decode/prefill speed, no speculation ==" | tee -a "$LOG"
for m in ~/models/qwen3.5-4b-*.gguf; do
  "$BIN/llama-bench" -m "$m" -t 4,6,8 -p 512 -n 128 -fa 1 -r 3 2>/dev/null | tee -a "$LOG"
  sleep 45
done

echo "== 2. effective speed with MTP self-speculation (server timings) ==" | tee -a "$LOG"
PROMPTS=(
  "Write a Python function that parses an ISO-8601 date string and returns a datetime. Include docstring and tests."
  "Explain how a transformer's attention mechanism works to a high school student, in about 300 words."
  "List 15 practical tips for saving battery on an Android phone, one line each."
)
for m in ~/models/qwen3.5-4b-*.gguf; do
  for spec in none mtp2 mtp3; do
    case $spec in
      none) S=() ;;
      mtp2) S=(--spec-type draft-mtp --spec-draft-n-max 2) ;;
      mtp3) S=(--spec-type draft-mtp --spec-draft-n-max 3) ;;
    esac
    "$BIN/llama-server" -m "$m" -t 6 -c 4096 -fa on -ctk q8_0 -ctv q8_0 --jinja \
      --reasoning off --port 8099 "${S[@]}" >/dev/null 2>&1 &
    PID=$!
    until curl -s localhost:8099/health | grep -q ok; do sleep 1; kill -0 $PID 2>/dev/null || break; done
    for p in "${PROMPTS[@]}"; do
      R=$(curl -s localhost:8099/v1/chat/completions -H 'Content-Type: application/json' \
        -d "{\"messages\":[{\"role\":\"user\",\"content\":\"$p\"}],\"max_tokens\":256,\"temperature\":0}")
      TPS=$(echo "$R" | grep -o '"predicted_per_second":[0-9.]*' | cut -d: -f2)
      ACC=$(echo "$R" | grep -o '"draft_n_accepted":[0-9]*' | cut -d: -f2)
      printf '%-40s %-5s %6.1f tok/s  accepted=%s\n' "$(basename "$m")" "$spec" "${TPS:-0}" "${ACC:--}" | tee -a "$LOG"
    done
    kill $PID; wait $PID 2>/dev/null; sleep 30
  done
done
echo "Saved to $LOG"
