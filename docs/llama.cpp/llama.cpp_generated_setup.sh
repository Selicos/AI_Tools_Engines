#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Fedora Dual-GPU Setup: Qwen4-35B-A3B (UD-IQ4_XS) via llama.cpp
# Target Hardware: AM4 + 64GB DDR4-3200 + RTX 4070 Super (12GB) + RTX 3060 (12GB)
# ==============================================================================

# --- Configuration Variables ---
WORK_DIR="$HOME/git/ll qwen4-setup"
LLAMA_DIR="$WORK_DIR/llama.cpp"
MODEL_DIR="$WORK_DIR/models/Qwen4-35B-A3B-GGUF"
MODEL_FILE="$MODEL_DIR/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
PORT=8080

# ------------------------------------------------------------------------------
# STEP 1: Install Build Dependencies & CUDA Toolkit on Fedora
# ------------------------------------------------------------------------------
# Installs C/C++ build tools, CMake, Git, Python/pip, and NVIDIA CUDA compiler.
# Note: Assumes RPM Fusion Nonfree / NVIDIA drivers are already active.
echo "[Step 1/5] Installing Fedora build dependencies and CUDA toolkit..."
sudo dnf install -y \
  git cmake ninja-build gcc gcc-c++ make \
  python3 python3-pip \
  xorg-x11-drv-nvidia-cuda cuda-toolkit

# Ensure nvcc is in PATH for this session (Fedora often installs CUDA to /usr/local/cuda)
if [ -d "/usr/local/cuda/bin" ]; then
  export PATH="/usr/local/cuda/bin:$PATH"
  export LD_LIBRARY_PATH="/usr/local/cuda/lib64:${LD_LIBRARY_PATH:-}"
fi

# Verify CUDA compiler and GPU visibility before compiling
nvcc --version
nvidia-smi

# ------------------------------------------------------------------------------
# STEP 2: Clone and Build llama.cpp with Dual-Architecture CUDA Support
# ------------------------------------------------------------------------------
# Compiles llama-server and llama-cli specifically for:
#   - sm_89: RTX 4070 Super (Ada Lovelace)
#   - sm_86: RTX 3060 (Ampere)
# Uses Ninja for fast parallel compilation across your AM4 CPU cores.
echo "[Step 2/5] Cloning and compiling llama.cpp..."
mkdir -p "$WORK_DIR"
if [ ! -d "$LLAMA_DIR" ]; then
  git clone https://github.com "$LLAMA_DIR"
else
  git -C "$LLAMA_DIR" pull --ff-only
fi

cmake -S "$LLAMA_DIR" -B "$LLAMA_DIR/build" -G Ninja \
  -DBUILD_SHARED_LIBS=OFF \
  -DGGML_CUDA=ON \
  -DCMAKE_CUDA_ARCHITECTURES="86;89" \
  -DCMAKE_BUILD_TYPE=Release

cmake --build "$LLAMA_DIR/build" -j "$(nproc)" --target llama-server llama-cli

# ------------------------------------------------------------------------------
# STEP 3: Download Qwen4-35B-A3B (UD-IQ4_XS Quantization)
# ------------------------------------------------------------------------------
# Downloads the ~32GB split GGUF (~20.5GB active weights + ~11.5GB Engram table).
# Uses huggingface_hub CLI for resumable, multi-threaded downloads.
echo "[Step 3/5] Downloading Qwen4-35B-A3B UD-IQ4_XS GGUF..."
pip install --user -U "huggingface_hub[cli]"
export PATH="$HOME/.local/bin:$PATH"

mkdir -p "$MODEL_DIR"
hf download unsloth/Qwen4-35B-A3B-GGUF \
  --include "UD-IQ4_XS/*" \
  --local-dir "$MODEL_DIR"

# ------------------------------------------------------------------------------
# STEP 4: Generate Standalone Launch Script
# ------------------------------------------------------------------------------
# Creates run-qwen4.sh with tuned dual-GPU memory flags:
#   -ngl 99                          : Offloads all transformer & MoE layers to VRAM
#   -ot per_layer_token_embd=CPU     : Pins the ~11.5GB Engram table to 64GB DDR4 RAM
#   --tensor-split 0.48,0.52         : Leaves ~500MB extra display buffer on GPU 0
#   --spec-type draft-mtp            : Enables built-in Multi-Token Prediction (~1.3x speed)
#   -fa on -ctk q8_0 -ctv q8_0       : Flash Attention + 8-bit KV cache for 64K context
echo "[Step 4/5] Generating launcher script at $WORK_DIR/run-qwen4.sh..."

cat <<EOF > "$WORK_DIR/run-qwen4.sh"
#!/usr/bin/env bash
set -euo pipefail

# Check GPU order with 'nvidia-smi' if you need to adjust --tensor-split:
# Default assumes GPU 0 = RTX 4070 Super (Display), GPU 1 = RTX 3060 (Compute)
exec "$LLAMA_DIR/build/bin/llama-server" \\
  --model "$MODEL_FILE" \\
  -ngl 99 \\
  --tensor-split 0.48,0.52 \\
  --load-mode mmap \\
  --lazy-mode on \\
  -ot per_layer_token_embd=CPU \\
  --spec-type draft-mtp \\
  --spec-draft-n-max 2 \\
  -fa on \\
  -ctk q8_0 -ctv q8_0 \\
  -c 65536 \\
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 \\
  --host 0.0.0.0 --port $PORT
EOF

chmod +x "$WORK_DIR/run-qwen4.sh"

# ------------------------------------------------------------------------------
# STEP 5: Launch the Server
# ------------------------------------------------------------------------------
echo "[Step 5/5] Setup complete. Starting llama-server on http://localhost:$PORT ..."
exec "$WORK_DIR/run-qwen4.sh"
