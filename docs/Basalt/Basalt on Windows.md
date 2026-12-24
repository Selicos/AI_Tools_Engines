# Basalt on Windows

hf download hf://jesdga/Qwen4-35B-A3B-Basalt/Qwen4-35B-A3B-NVFP4.basalt --local-dir D:\LLM\Models\basalt
cd C:\GIT\Basalt\basalt-v0.8.0-windows-x64\
uv sync
.\bin\basalt.exe serve --config .\basalt_config.json

config:

```json
{
  "version": 2,
  "models": [
    {
      "model": "D:/LLM/Models/basalt/Qwen4-35B-A3B-NVFP4.basalt",
      "alias": "qwen4",
      "gpu": 0,
      "kv": "int8",
      "max-context": 524192
    }
  ],
  "server": {
    "port": 8080
  }
```
