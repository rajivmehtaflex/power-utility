# Provider Notes

## Provider Comparison

| Provider | Admin path | Own sshd | Login | Persistence | Notes |
|---|---|---|---|---|---|
| Modal | Alias written by `modal-deploy-ssh` | Port 22, all interfaces | `root` | Only `/workspace`. Everything installed is lost when the function ends, so each respawn needs a full provision or an image with the packages baked in | The sandbox may block user namespaces (**unverified**). The function timeout ends the session |
| RunPod | `ssh.runpod.io -p <port> root` | 22 in the pod (**unverified**) | `root` | Pod disk survives stop and start (**unverified**) | GPU images often put a different `python3` first on `PATH`, which is the case the Python guard exists for |
| Codespaces | Alias using `gh cs ssh` as `ProxyCommand` | `127.0.0.1:2222` | `codespace`, passwordless `sudo` | Root filesystem survives while the codespace exists | The idle auto-stop may not count tunnel traffic as activity (**unverified**). Keep an SSH or VS Code session open, or raise the timeout |
| Colab | `colab ssh -s <name> -- <cmd>` or the bridge alias | 2222 | `root` | Nothing. The VM is deleted when idle | One SSH session per runtime (HTTP 429). If an agent already holds the bridge, run the payload through that session. Needs the paid tier with a positive balance. Never touch `g-check-pi-exp` |

## Sizing & Performance

- **CPU / RAM:** 2 vCPUs work for light use, but software rendering in Chrome competes with Xpra's encoder. Recommend **4+ vCPUs**, and a GPU such as a **T4** when the web page or app itself needs GPU acceleration.
- **Localhost web apps:** The remote browser runs directly on the runtime, so `http://localhost:<port>` loads services running on the runtime without any SSH port forwarding.
- **NVIDIA NVENC (unverified):** On NVIDIA GPU runtimes, the Xpra repository also publishes `xpra-codecs-nvidia` (Suggested by `xpra`), which can be installed manually if hardware-accelerated Xpra encoding is desired.

## Provider Validation Matrix

| Provider | Status |
|---|---|
| Colab | Architecture validated on 2026-12-07 with audio off. Needs re-validation with `xpra desktop` and default port `22022` |
| Modal | Not validated |
| RunPod | Not validated |
| Codespaces | Not validated |
