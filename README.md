# ✈️ Airplane Mode AI

**A private AI chat that runs entirely on your phone, even in airplane mode.**

No internet, no account, no cloud: the AI model (Qwen3.5-4B) runs on the phone itself, so nothing you type ever leaves it.
Tuned for the Galaxy Z Fold8 Ultra (Snapdragon 8 Elite Gen 5); it should work on any recent
Android phone with 12 GB+ of RAM.

<p align="center">
  <img src="docs/airplane-mode-demo.png" width="300" alt="Answering a question with airplane mode on">
  &nbsp;&nbsp;
  <img src="docs/conversation-demo.png" width="300" alt="A conversation that remembers earlier messages">
</p>
<p align="center"><i>Left: answering with airplane mode on (note the ✈ in the status bar). Right: it remembers the whole conversation.</i></p>

---

## 📱 Set it up on your phone (about 5 minutes)

Do this **on the phone**, on Wi-Fi.

### Step 1: Install the app
1. Tap: **[⬇️ Download AirplaneModeAI.apk](https://github.com/dantecomedia/airplane-mode-ai/raw/main/dist/AirplaneModeAI.apk)** (6 MB)
2. Open the downloaded file and tap **Install**.
   - If Android blocks it: tap **Settings**, turn on **Allow from this source**, go back and tap **Install**.
   - If Play Protect warns you: tap **More details**, then **Install anyway**. This happens because the app isn't from the Play Store.

### Step 2: Download the AI model inside the app
1. Open **Airplane Mode AI** and tap **Allow** for notifications.
2. On the **Balanced (Recommended)** card, tap **Download · 2.8 GB**. It shows progress and time left (about 3 minutes on fast Wi-Fi). If it gets interrupted, tap **Download** again and it resumes.

### Step 3: Start chatting
When the download finishes, the model starts by itself and the chat opens (10–20 seconds). **You're done.** 🎉 From then on, opening the app takes you straight to the chat.

> Already have a `.gguf` file? Tap **Already have a .gguf file? Import it** instead of Download.

---

## 💬 Using it
It works like the chat apps you already know, except everything stays on your phone.

| You want to… | Do this |
|---|---|
| Chat | Type and tap **↑**. It remembers everything earlier in the conversation. Works in airplane mode. |
| See past conversations | Tap **☰** (top left). Chats are grouped by Today, Yesterday and so on, and can be searched. On the Fold's inner screen the list stays open on the left. |
| Start a new conversation | Tap the **pencil** (top right) or **New chat** in the list. |
| Rename or delete a chat | In the list, tap **⋯** next to it (or long-press it). |
| Get smarter answers on hard questions | Turn on **Think** in the message box. It reasons first: slower, but better. |
| Change or edit a message | Tap the **pencil** under your message, edit it and tap **Send**. |
| Try a different answer | Tap **Retry** under the last reply. |
| Copy text or code | **Copy** under a reply, or **Copy** on any code block. |
| Switch models | Tap the model name at the top (e.g. **Balanced ▾**). |
| Settings, speed test, delete all chats | **☰ → Models & settings** at the bottom of the list. |

Conversations are saved only on the phone, in the app's private storage. Uninstalling the app deletes them.

## 🚀 Make it faster
- Turn on **Settings → Battery → Performance profile → Enhanced**.
- Keep the phone cool. It slows down when hot (the top bar shows *warm*, *hot* or *throttling*). Taking the case off helps.
- Want even more speed? Try the smaller model: **[⬇️ Version A (2.45 GB, fastest)](https://huggingface.co/iamrahulinc/Qwen3.5-4B-Mobile-GGUF/resolve/main/qwen3.5-4b-A-q4_0-speed.gguf)**. Or just tap **Download** on the **Fastest** card in the app.

## 🛠 Something not working?
| Problem | Fix |
|---|---|
| "App not installed" | Uninstall any older version first, then install again. |
| Download stopped | Tap **Download** again; it resumes where it stopped. Make sure you have 3 GB free. |
| "Engine stopped" | Close other heavy apps and try again. If it keeps happening, open **☰ → Models & settings → Technical log** and [open an issue](https://github.com/dantecomedia/airplane-mode-ai/issues) with a screenshot. |
| Slow (under 10 tok/s) | Check that the phone isn't hot or in power-saving mode, and keep **Speed boost** on High. |

---

## 📦 All downloads
| What | Link |
|---|---|
| Android app | [AirplaneModeAI.apk](https://github.com/dantecomedia/airplane-mode-ai/raw/main/dist/AirplaneModeAI.apk) · all versions on the [Releases page](https://github.com/dantecomedia/airplane-mode-ai/releases) |
| **B: mobile-mix (recommended)** | [qwen3.5-4b-B-mobile-mix.gguf](https://huggingface.co/iamrahulinc/Qwen3.5-4B-Mobile-GGUF/resolve/main/qwen3.5-4b-B-mobile-mix.gguf) · 2.8 GB · best quality |
| A: speed | [qwen3.5-4b-A-q4_0-speed.gguf](https://huggingface.co/iamrahulinc/Qwen3.5-4B-Mobile-GGUF/resolve/main/qwen3.5-4b-A-q4_0-speed.gguf) · 2.45 GB · fastest |
| C: standard Q4_K_M | [qwen3.5-4b-C-q4_k_m-ref.gguf](https://huggingface.co/iamrahulinc/Qwen3.5-4B-Mobile-GGUF/resolve/main/qwen3.5-4b-C-q4_k_m-ref.gguf) · 2.8 GB · reference |
| All model files | [huggingface.co/iamrahulinc/Qwen3.5-4B-Mobile-GGUF](https://huggingface.co/iamrahulinc/Qwen3.5-4B-Mobile-GGUF) |
| Checksums | [models/SHA256SUMS](models/SHA256SUMS) |

The models are hosted on Hugging Face because each file is over GitHub's size limit.

---

## 🔬 Technical details (for developers)

### Why a plain 4-bit download tops out at about 15–20 tok/s

Generating tokens on a phone is limited by **memory bandwidth**, not compute. Every new
token has to stream every weight from RAM once.

| | |
|---|---|
| Phone | Snapdragon 8 Elite Gen 5 for Galaxy, LPDDR5X, 12/16 GB |
| Usable bandwidth (CPU) | ~60–70 GB/s in practice (~85 GB/s theoretical) |
| Qwen3.5-4B at 4.5 bits | ~2.3 GB read **per token** |
| **Hard ceiling, no tricks** | **~26–30 tok/s**; real-world ~15–22 |

So quantization alone cannot reach 50 tok/s. The way past the ceiling is to get **more than one
token out of each pass over the weights**.

### The approach, in three layers

#### 1. Bandwidth-optimal quantization (≈ +20–30% over a naive GGUF)
* **Q4_0 + importance matrix** as the base type. On Arm, llama.cpp repacks Q4_0 at load time
  into interleaved 8-row blocks for the `i8mm` instructions, and KleidiAI adds micro-kernels for
  the Oryon cores. This is the fastest 4-bit path on Snapdragon CPUs.
* **The hidden cost is the LM head.** Qwen3.5 has a 248,320-token vocabulary × 2560 dims =
  **636M parameters (~16% of the model)**. Because it is tied to the embeddings, it is read in
  full for every token. Variant A puts it at Q4_0 for speed; variant B uses Q6_K for quality.
  The benchmark decides which to keep.
* **Mixed precision where it's cheap.** The Gated-DeltaNet (linear attention) layers carry a
  recurrent state, so their small gate/output projections are the most quantization-sensitive.
  They get 8 bits. The FFNs (~57% of the weights) stay at 4 bits.

#### 2. Self-speculative decoding with Qwen's own MTP head (≈ 1.6–2.2×)
Qwen3.5 ships a built-in **Multi-Token-Prediction layer**. We keep it in the GGUF, and llama.cpp's
`--spec-type draft-mtp` uses it to draft 2–3 tokens. The main model then verifies them **in one
pass over the weights**. Verifying 3 tokens costs about the same bandwidth as generating 1. No
second model and no extra RAM are needed, and the output is identical to normal decoding.

#### 3. Architecture advantages that are already there
Only 8 of the 32 layers use full attention; the other 24 are linear attention with a fixed-size
state. The KV cache stays small, so speed holds up at long context (16K is fine on 12 GB).

#### Expected results (to be confirmed by `03_phone_bench.sh`)
| Config | Decode tok/s (estimate) |
|---|---|
| Q4_K_M from the internet (reference) | 13–18 |
| Variant A/B, no speculation | 17–22 |
| **Variant A/B + MTP (draft 3)** | **28–40** (code/lists highest, creative prose lowest) |
| Qwen3.5-2B, same pipeline (fallback) | 50–70 |

**Being straight about 50 tok/s:** a sustained 50 tok/s from a *4B* model is beyond what this
phone's RAM bandwidth allows today. 30–40 tok/s is realistic, with bursts above that on
predictable text. If 50+ is a hard requirement, run the same pipeline on Qwen3.5-2B: set
`HF_REPO=Qwen/Qwen3.5-2B` in step 1.

### How the app works
The app ships llama.cpp's `llama-server`, compiled for arm64 with KleidiAI and i8mm/dotprod,
as a native executable. A foreground service runs it bound to `127.0.0.1` only, with MTP self-speculative
decoding on. The chat UI talks to it locally, and nothing leaves the phone. Other apps on the phone can use the same
OpenAI-compatible API at `http://127.0.0.1:8080/v1`.

Build it yourself (Linux x86-64): run `scripts/server_quantize.sh` once, then
`KS_PASS=<your key password> android/build_on_server.sh`. It downloads its own JDK, Android SDK/NDK and Gradle into
`~/airplane-mode-ai` (override with `ROOT=`), and creates a signing key on first run (`KS_FILE`, `KS_ALIAS` to reuse one).

### Quality of the three quantizations (wikitext-2 perplexity, lower is better)
| File | Size | PPL | vs. bf16 |
|---|---|---|---|
| bf16 original | 8.1 GB | 9.384 | — |
| **B – mobile-mix** (recommended) | 2.7 GB | **9.467** | +0.9% |
| C – Q4_K_M reference | 2.7 GB | 9.511 | +1.4% |
| A – Q4_0 speed | 2.3 GB | 9.704 | +3.4% |

### Low-bit experiment (1-, 2- and 3-bit)
Smaller files are on Hugging Face in the [`low-bit/`](https://huggingface.co/iamrahulinc/Qwen3.5-4B-Mobile-GGUF/tree/main/low-bit) folder.
You can also download them in the app: **☰ → Models & settings → Smaller downloads · experimental**.
They're **smaller, not faster**: on an ARM64 Android emulator the 2-bit mobile file wrote 42.5 tok/s against 47.4 for the
4-bit Balanced file, and read prompts 2.5× slower, because 2-bit weights take more arithmetic to unpack.

| File | Size | PPL | vs. bf16 |
|---|---|---|---|
| 3-bit IQ3_XXS | 2.00 GB | 10.58 | +13% |
| 2-bit mobile mix | 1.94 GB | 11.14 | +19% |
| 2-bit Q2_K | 2.02 GB | 11.24 | +20% |
| 2-bit IQ2_M | 1.84 GB | 11.57 | +23% |
| 1-bit IQ1_M (experimental) | 1.54 GB | 26.68 | +184% |
| 1-bit Q1_0 (not published) | 1.06 GB | 651,903 | unusable |

Post-training quantization can't take a 16-bit-trained model to 1 bit. That needs quantization-aware training, as BitNet does.

### Steps (Termux route)
1. **Mac:** `./scripts/01_mac_quantize.sh` (downloads ~9 GB, takes 30–60 min). Output goes to
   `models/`, along with `perplexity.txt` so you can compare quality.
2. Copy `models/qwen3.5-4b-{A,B,C}-*.gguf` to the phone's `Download/qwen/` folder.
3. **Phone (Termux):** `bash 02_phone_setup.sh`, then `bash 03_phone_bench.sh`.
4. **Daily use:** `bash 04_phone_run.sh`, then open `http://127.0.0.1:8080` in Chrome on the phone.

### Phase 2 (optional): NPU for prompt processing
The Hexagon NPU backend in llama.cpp (`scripts/snapdragon/build.py --target adb`, which needs
Docker) speeds up **prefill** (reading long prompts and documents) by several times. It does not
speed up decode, which is still bandwidth-bound, and the backend is still experimental. Add it
once phase 1 works.
