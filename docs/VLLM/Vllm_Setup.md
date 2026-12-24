# VLLM Inference Server Setup Guide (AMD ROCM)

**Target:** Remote Ubuntu Server (Strix Halo 395+ / AMD ROCM)
**Purpose:** Guides for setting up a reliable, high-availability vLLM API server that starts automatically on boot and is accessible over SSH.

---

## 📚 Section 1: Prerequisites & Initial Setup (Phase 1)

This section must be executed on the remote Ubuntu machine via an initial connection (e.g., using SSH). This ensures all necessary tools are present before configuring the service.

### 1.1 System Dependencies Installation

We need to install core development tools, Python environment managers, and specific libraries required for vLLM and model handling.

**Action:** Run the following commands sequentially in the remote terminal:

```bash
# Update system packages
sudo apt update && sudo apt upgrade -y

# Install essential build tools and dependencies
sudo apt install -y python3-pip git wget

# Install PyTorch with ROCM support (Specific version may be required, check AMD documentation)
# Example for a standard setup:
pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/rocm5.7

# Install vLLM and other necessary tools
pip install "vllm[openai]" huggingface-cli
```

### 1.2 Directory Structure and User Setup

For security and maintainability, the service should run under a dedicated non-root user account. All models must be stored in one central location.

**Action:** Execute these steps:

```bash
# Create a dedicated non-root service user (replace 'vllmuser' with a desired username)
sudo adduser --disabled-password --gecos "" vllmuser

# Create the centralized model repository directory
sudo mkdir -p /mnt/models/llm
sudo chown -R vllmuser:vllmuser /mnt/models/llm

# Set permissions for service user
sudo chmod 755 /mnt/models/llm
```

---

## 🛠️ Section 2: Service Deployment (Phase 2)

This phase ensures the server starts automatically and self-heals. We use `systemd` for robust process management.

### 2.1 Creating the Systemd Unit File

Create the file `/etc/systemd/system/vllm-server.service` with the following content:

```ini
[Unit]
Description=vLLM High-Throughput Inference Server (ROCM)
After=network.target

[Service]
Type=simple
User=vllmuser # Must match the user created above
Group=vllmuser
WorkingDirectory=/home/vllmuser/venv # Assuming a virtual environment setup here

# IMPORTANT: Set the correct ROCM visibility variable for GPU selection
Environment="HIP_VISIBLE_DEVICES=all" 

# Adjust this path if vLLM is not installed globally or in the expected location
ExecStart=/usr/bin/python3 -m vllm.entrypoints.openai.api_server \
    --host 0.0.0.0 \
    --port 8000 \
    --gpu-memory-utilization 0.9

# Critical for reliability: restart on failure
Restart=on-failure
RestartSec=15

[Install]
WantedBy=multi-user.target
```

### 2.2 Activating the Service

After creating the file, run these commands in the terminal with `sudo`:

```bash
# Reload systemd manager configuration
sudo systemctl daemon-reload

# Enable the service to start on boot
sudo systemctl enable vllm-server.service

# Start the service immediately
sudo systemctl start vllm-server.service

# Check status and logs for verification
sudo systemctl status vllm-server.service
journalctl -u vllm-server.service -f
```
