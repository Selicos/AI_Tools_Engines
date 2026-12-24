# Deploying Inkling 2 Mini on AMD Strix Halo with Gufo (Fedora Linux)

This guide covers updating Fedora drivers and ROCm packages, installing build dependencies via `dnf`, downloading the `Mainline_Support` GGUF weights, compiling and installing `sebt3/inkling-2-mini-gufo-extension` alongside an existing Gufo deployment, and configuring the server to run persistently at boot via `systemd`.

---

## 1. Repository & Architecture Overview

* **Extension Repository:** `https://github.com/sebt3/inkling-2-mini-gufo-extension`
* **Model Weights:** `unsloth/Inkling-2-Mini-GGUF` (Hugging Face, `Mainline_Support` subdirectory)
* **Target Hardware:** AMD Ryzen AI Max / Strix Halo (`gfx1151` iGPU)
* **Compatibility Requirements:**
  * Existing **Gufo** installation version `0.33.0` or newer (Extension API `0.2.21`+) built with extension SDK headers enabled.
  * Native HIP execution for the `inkling2_loop` looped-transformer MoE architecture (48 layer applications with the middle 12 layers executed 3x, 40 sliding-window-1024 slots, 8 global slots, and per-slot short-conv state).
  * Integrates directly into Gufo's continuation cache for prefix reuse and checkpoint restore, supporting continuous batching (`--sessions 4`), tool calls, reasoning blocks, and vision (`mmproj`).

---

## 2. System & Driver Updates (Fedora)

Ensure your Fedora kernel, `amdgpu` firmware, Mesa/Vulkan stack, and installed ROCm packages are current so `gfx1151` memory allocation and HIP kernels operate cleanly.

### Update Kernel, Firmware, and ROCm Stack

```bash
sudo dnf upgrade --refresh
```

If a new kernel or `linux-firmware` package was installed, reboot before compiling or serving:

```bash
sudo reboot
```

### Verify GPU & ROCm Visibility

Confirm that your user belongs to the `render` and `video` groups and that ROCm detects `gfx1151`:

```bash
# Ensure current user has GPU device permissions
sudo usermod -aG render,video $USER

# Verify ROCm agent / GPU architecture detection
rocminfo | grep -E "Name:|Marketing Name:"
```

*(Note: If you just added your user to `render` or `video`, log out and back in for group membership to take effect.)*

---

## 3. Installing Build & Runtime Dependencies via `dnf`

The extension compiles a native HIP shared library and an ICU-backed host/tokenizer module against your Gufo SDK. Install the required Fedora development packages using `dnf`:

```bash
sudo dnf install -y   git   cmake   ninja-build   gcc-c++   pkgconf-pkg-config   libicu   libicu-devel   rocm-hip   rocm-hip-devel   rocm-devel   python3-pip
```

### Install Hugging Face CLI (for Model Downloads)

If you do not already have `hf` (`huggingface-cli`) installed:

```bash
pip install --user -U "huggingface_hub[cli]"
```

Verify your existing Gufo installation and SDK readiness before proceeding:

```bash
gufo --version
gufo diagnose
```

---

## 4. Downloading the Model Weights

The HIP extension expects the `inkling2_loop` GGUF tensor layout. **Do not** download the GGUF files from the root of `unsloth/Inkling-2-Mini-GGUF`, as those use Unsloth's custom layout. Pull the weights from the `Mainline_Support/` subdirectory and rename the `.gguf_file` extension to `.gguf`.

```bash
mkdir -p ~/models/inkling-2-mini
cd ~/models/inkling-2-mini

# 1. Download main model weights from Mainline_Support (UD-Q4_K_M recommended for Strix Halo)
hf download unsloth/Inkling-2-Mini-GGUF   Mainline_Support/Inkling-2-Mini-UD-Q4_K_M.gguf_file   --local-dir .

# Rename .gguf_file to .gguf so Gufo recognizes the format
mv Mainline_Support/Inkling-2-Mini-UD-Q4_K_M.gguf_file ./Inkling-2-Mini-UD-Q4_K_M.gguf
rmdir Mainline_Support

# 2. (Optional) Download the vision projector from the repository root
hf download unsloth/Inkling-2-Mini-GGUF   Inkling-2-Mini-mmproj-BF16.gguf   --local-dir .
```

*(Note: Omit `Inkling-2-Mini-mmproj-BF16.gguf` if you only plan to run text workloads and want to conserve unified memory.)*

---

## 5. Building & Installing the Gufo Extension

Clone `sebt3/inkling-2-mini-gufo-extension` and use Gufo's extension manager to build and register the module into your existing Gufo deployment:

```bash
mkdir -p ~/src
cd ~/src

git clone https://github.com/sebt3/inkling-2-mini-gufo-extension.git
cd inkling-2-mini-gufo-extension

# Build HIP/ICU modules and register with your active Gufo installation
gufo extension install . --yes
```

### Custom / Non-Global Gufo Builds

If your Gufo binary is built from source (e.g., via Nix or a custom CMake prefix) and is not globally on your `PATH`, call the binary directly:

```bash
/path/to/gufo/bin/gufo extension install . --yes
```

Verify that Gufo lists the installed extension:

```bash
gufo extension list
```

---

## 6. Manual Testing & Usage

Run a foreground test to verify model loading, HIP kernel initialization, and OpenAI-compatible API responses:

```bash
gufo serve llm   -m ~/models/inkling-2-mini/Inkling-2-Mini-UD-Q4_K_M.gguf   --mmproj ~/models/inkling-2-mini/Inkling-2-Mini-mmproj-BF16.gguf   --host 127.0.0.1   --port 8080   -c 65536   --sessions 4
```

### Key Runtime Flags

* `-m <path>`: Path to the `Mainline_Support` `.gguf` file.
* `--mmproj <path>`: Enables multimodal vision support (omit for text-only mode).
* `-c 65536`: Sets context size (adjust based on available unified RAM allocation in BIOS/kernel).
* `--sessions 4`: Enables continuous batching across 4 concurrent slots while preserving continuation cache prefix reuse.
* `--host 0.0.0.0`: Bind to all interfaces if accessing the API from other machines on your LAN.

### Quick API Health Check

In a second terminal, query the local endpoint:

```bash
curl -s http://127.0.0.1:8080/v1/chat/completions   -H "Content-Type: application/json"   -d '{
    "model": "inkling-2-mini",
    "messages": [{"role": "user", "content": "Confirm you are running on Strix Halo."}]
  }'
```

---

## 7. Running at Boot via `systemd`

To keep `gufo serve llm` running automatically at startup and restart on failure, create a dedicated `systemd` service.

### Option A: User-Level `systemd` Service (Recommended for Workstation Setups)

Running as a user service keeps model paths and Gufo extension registrations in your user environment (`~/.local` / `~/.config`).

1. **Create the user unit directory and service file:**

```bash
mkdir -p ~/.config/systemd/user

cat << 'EOF' > ~/.config/systemd/user/gufo-inkling2.service
[Unit]
Description=Gufo LLM Server (Inkling 2 Mini on Strix Halo)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
# Replace %h with your explicit home path if using custom binaries outside standard PATH
Environment="PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin"
ExecStart=/usr/bin/env gufo serve llm   -m %h/models/inkling-2-mini/Inkling-2-Mini-UD-Q4_K_M.gguf   --mmproj %h/models/inkling-2-mini/Inkling-2-Mini-mmproj-BF16.gguf   --host 127.0.0.1   --port 8080   -c 65536   --sessions 4
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
```

*(Note: If `gufo` is installed in a custom directory such as `/opt/gufo/bin/gufo` or a Nix profile path, replace `/usr/bin/env gufo` with the exact absolute path to the `gufo` binary.)*

1. **Enable linger so the service starts at boot even before you log in:**

```bash
sudo loginctl enable-linger $USER
```

1. **Reload `systemd`, enable at boot, and start the service:**

```bash
systemctl --user daemon-reload
systemctl --user enable --now gufo-inkling2.service
```

1. **Check service status and live logs:**

```bash
systemctl --user status gufo-inkling2.service
journalctl --user -u gufo-inkling2.service -f
```

### Option B: System-Wide `systemd` Service (Headless / Multi-User Server)

If you prefer a system-level daemon running under your user account (with `render,video` group membership):

```bash
sudo tee /etc/systemd/system/gufo-inkling2.service > /dev/null << EOF
[Unit]
Description=Gufo LLM Server (Inkling 2 Mini on Strix Halo)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=$USER
Group=$USER
SupplementaryGroups=render video
Environment="HOME=/home/$USER"
Environment="PATH=/home/$USER/.local/bin:/usr/local/bin:/usr/bin:/bin"
ExecStart=/usr/bin/env gufo serve llm   -m /home/$USER/models/inkling-2-mini/Inkling-2-Mini-UD-Q4_K_M.gguf   --mmproj /home/$USER/models/inkling-2-mini/Inkling-2-Mini-mmproj-BF16.gguf   --host 127.0.0.1   --port 8080   -c 65536   --sessions 4
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now gufo-inkling2.service
sudo systemctl status gufo-inkling2.service
```

---

## 8. Updating Gufo & The Extension Later

Whenever you update your core Gufo build or pull upstream fixes for the extension, recompile the extension against the updated Gufo SDK headers and restart the service:

```bash
cd ~/src/inkling-2-mini-gufo-extension
git pull
gufo extension install . --yes

# Restart the systemd service (user-level example)
systemctl --user restart gufo-inkling2.service
```
