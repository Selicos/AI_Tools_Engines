#!/usr/bin/env bash
set -euo pipefail

hf download hf://unsloth/Qwen4-35B-A3B-GGUF/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf --local-dir $HOME/models/unsloth/Qwen4-35B-A3B/



LLAMA_SERVER="/home/sean/git/llama.cpp/build/bin/llama-server"
MODEL_DIR="/home/sean/models/unsloth/Qwen4-35B-A3B"

# Automatically grabs the single GGUF or shard 00001 (ignoring the /MTP subfolder)
MODEL_PATH=$(find "$MODEL_DIR" -maxdepth 1 -type f \( -name "*UD-Q4_K_XL*-00001-of-*.gguf" -o -name "*UD-Q4_K_XL*.gguf" \) | sort | head -n 1)

if [[ -z "$MODEL_PATH" ]]; then
  echo "Error: Could not find UD-Q4_K_XL GGUF in $MODEL_DIR"
  exit 1
fi

# Verify GPU 0 = RTX 4070 Super, GPU 1 = RTX 3060 via nvidia-smi
export CUDA_VISIBLE_DEVICES=0,1

exec "$LLAMA_SERVER" \
  --model "$MODEL_PATH" \
  --alias "qwen4-35b-a3b" \
  --host 0.0.0.0 \
  --port 8080 \
  --ctx-size 262144 \
  --parallel 1 \
  --n-gpu-layers 99 \
  --split-mode layer \
  --tensor-split 0.52,0.48 \
  --load-mode mmap \
  --lazy-mode on \
  -ot "per_layer_token_embd=CPU" \
  --flash-attn on \
  --cache-type-k q8_0 \
  --cache-type-v q8_0 \
  --spec-type draft-mtp \
  --spec-draft-n-max 2 \
  --batch-size 2048 \
  --ubatch-size 512 \
  --threads 12 \
  --temp 1.0 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0.0 \
  --metrics
