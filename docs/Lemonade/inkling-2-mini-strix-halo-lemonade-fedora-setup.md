# Inkling 2 Mini on AMD Strix Halo (`gfx1151`) with Lemonade Server (Fedora Linux)

This guide covers installing **Lemonade Server** on Fedora Linux for AMD Strix Halo (`gfx1151`), configuring either the native ROCm `llamacpp` backend or your existing **Gufo** binary (with `sebt3/inkling-2-mini-gufo-extension`), registering the `Mainline_Support` GGUF weights, and running Lemonade at boot via `systemd`.

---

## 1. System & Driver Updates (Fedora)

Before installing Lemonade or pulling backends, ensure your kernel, AMD GPU firmware, and ROCm runtime packages are current.

```bash
sudo dnf upgrade --refresh
sudo dnf install -y rocm-smi rocminfo podman
```

* **`podman`:** Recommended if you intend to use Lemonade's containerized Strix Halo backends (such as `llamacpp:halobox` or `llamacpp:nathanw`).
* **Device Permissions:** Ensure your user account (and the `lemonade` service user, if using the system-wide service) has access to `/dev/kfd` and `/dev/dri`:

```bash
sudo usermod -aG render,video $USER
rocminfo | grep -E "Name:|Marketing Name:"
```

*(If you modified group memberships, log out and back in or reboot before testing GPU inference.)*

---

## 2. Install Lemonade Server via `dnf`

Lemonade provides native Fedora packages through the `abn/lemonade` Copr repository:

```bash
sudo dnf copr enable -y abn/lemonade
sudo dnf install -y lemonade-server
```

* Use `sudo dnf install -y lemonade` instead if you also want the desktop application and system tray integration.
* Verify the CLI installation:

```bash
lemonade --version
```

---

## 3. Configure Your Inference Backend

Because `sebt3/inkling-2-mini-gufo-extension` compiles directly into your Gufo installation, you can run Inkling 2 Mini in Lemonade using either Lemonade's built-in ROCm `llamacpp` backend or by pointing Lemonade's `gufo` recipe to your existing Gufo binary.

### Option A: Native Lemonade `llamacpp` ROCm Backend

Install Lemonade's ROCm-enabled `llama.cpp` backend:

```bash
lemonade backends install llamacpp:rocm
```

*(Optional Strix Halo-tuned container backends can also be installed via `lemonade backends install llamacpp:halobox` or `lemonade backends install llamacpp:nathanw`.)*

### Option B: Route Lemonade to Your Existing Gufo Binary

If your existing Gufo build (`0.33.0`+) already has `sebt3/inkling-2-mini-gufo-extension` installed, configure Lemonade's `gufo` backend to use your compiled executable:

```bash
lemonade config set gufo.bin=/path/to/your/gufo
```

*(Replace `/path/to/your/gufo` with your actual binary path, such as `/usr/local/bin/gufo` or `~/.local/bin/gufo`.)*

---

## 4. Download & Register Inkling 2 Mini Weights

Standard `llama.cpp` and Gufo require the GGUF weights from the `Mainline_Support/` subdirectory of `unsloth/Inkling-2-Mini-GGUF` rather than the root repository files. Because Hugging Face hosts those files with a `.gguf_file` suffix, download and rename them into an `extra_models_dir` folder so Lemonade discovers them automatically.

### 1. Install Hugging Face CLI (if not already installed)

```bash
sudo dnf install -y python3-pip
pip install --user "huggingface_hub[cli]"
```

### 2. Download and Rename the Model Files

Choose a directory accessible to the user account running `lemond`:

* **For user-level service (`systemctl --user`):** `~/.local/share/lemonade/models/inkling-2-mini`
* **For system-wide service (`lemond.service`):** `/var/lib/lemonade/models/inkling-2-mini`

Example for a user-level setup:

```bash
mkdir -p ~/.local/share/lemonade/models/inkling-2-mini
cd ~/.local/share/lemonade/models/inkling-2-mini

# Download main weights (UD-Q4_K_M) and optional vision projector
hf download unsloth/Inkling-2-Mini-GGUF   Mainline_Support/Inkling-2-Mini-UD-Q4_K_M.gguf_file   Inkling-2-Mini-mmproj-BF16.gguf   --local-dir .

# Rename .gguf_file to .gguf for discovery
mv Mainline_Support/Inkling-2-Mini-UD-Q4_K_M.gguf_file ./Inkling-2-Mini-UD-Q4_K_M.gguf
rmdir Mainline_Support
```

*(If you already downloaded and renamed the files for Gufo, you can point `extra_models_dir` directly to your existing `~/models` parent folder instead of downloading a second copy.)*

### 3. Register `extra_models_dir` in Lemonade

```bash
lemonade config set extra_models_dir=$HOME/.local/share/lemonade/models
```

Lemonade scans `extra_models_dir` recursively and exposes discovered GGUF models with an `extra.` prefix (e.g., `extra.Inkling-2-Mini-UD-Q4_K_M`).

---

## 5. Running at Boot via `systemd`

The Fedora RPM provides `lemond.service`, which listens on `http://localhost:13305/api/v1` by default.

### Option A: User-Level Service (Recommended for Home-Directory Models & Custom Gufo Builds)

Running `lemond` as your own user avoids file permission issues with models stored in `$HOME` and uses your user config (`~/.config/lemonade/config.json`):

```bash
systemctl --user enable --now lemond
sudo loginctl enable-linger $USER
systemctl --user status lemond --no-pager
```

*(Note: `loginctl enable-linger` ensures the service starts immediately at system boot even before you log in interactively.)*

### Option B: System-Wide Service (`lemonade` system user)

If you prefer running `lemond` under the system `lemonade` account:

1. Store models in `/var/lib/lemonade/models` with readable permissions (`chmod -R a+rX /var/lib/lemonade/models`).
2. Ensure `/var/lib/lemonade/config.json` contains your `extra_models_dir` and `gufo.bin` settings (if applicable), and add the `lemonade` user to `render` and `video` if needed:

   ```bash
   sudo usermod -aG render,video lemonade
   sudo systemctl enable --now lemond
   sudo systemctl status lemond --no-pager
   ```

---

## 6. Verification & Usage

Once `lemond` is running, verify model discovery, load the model with your preferred context window, and test inference:

```bash
# Confirm extra.Inkling-2-Mini-UD-Q4_K_M appears in the list
lemonade list

# Load the model with a 64K context window and save the default options
lemonade load extra.Inkling-2-Mini-UD-Q4_K_M --ctx-size 65536 --save-options

# Start an interactive CLI chat session
lemonade chat extra.Inkling-2-Mini-UD-Q4_K_M
```

### OpenAI-Compatible API Endpoint

Any OpenAI-compatible client can connect to Lemonade at:

* **Base URL:** `http://localhost:13305/api/v1`
* **Model ID:** `extra.Inkling-2-Mini-UD-Q4_K_M`

---

## 7. Updating Later

To update Lemonade Server and your ROCm/system stack on Fedora:

```bash
sudo dnf upgrade --refresh lemonade-server
systemctl --user restart lemond   # or: sudo systemctl restart lemond
```

If using the `llamacpp:rocm` backend, update it via:

```bash
lemonade backends install llamacpp:rocm --force
```
