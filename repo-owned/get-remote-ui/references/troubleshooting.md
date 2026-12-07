# Troubleshooting

| Symptom | Likely Cause | Fix |
|---|---|---|
| No Access redirect on `verify.sh http <fqdn> --expect access` | Cloudflare Access application missing for `<fqdn>` | Create a self-hosted Access application for `<fqdn>` with an Allow policy in the Cloudflare Zero Trust dashboard, then re-run `verify.sh` |
| Cloudflare Error 1033 | Remote `cloudflared` connector is not running | Check `/var/lib/get-remote-ui/tunnel/` logs on the runtime or re-run `scripts/provision_host.sh` |
| HTTP 502 Bad Gateway | Isolated `sshd` (`sshd_xpra.conf`) is down or listening on the wrong port | Check `/run/sshd_xpra.pid` and `/var/log/sshd_xpra.log` on the runtime; verify `sshd -t -f /etc/ssh/sshd_xpra.conf` |
| `no xpra command found` over SSH | Python wrapper missing or `/usr/local/bin` not on non-interactive `PATH` | Re-run `scripts/provision_host.sh` to verify `runuser -u xpra -- xpra version` and `/usr/local/bin/xpra` |
| Python `ImportError` (e.g. `xpra.util.rectangle`) | Default `python3` on `PATH` does not match the Python ABI Xpra's `.so` modules were compiled against | Let `provision_host.sh`'s Python guard create `/usr/local/bin/xpra` pointing to the matching `/usr/bin/python3.X` |
| Host key changed after re-provisioning | Old `cloudflared` connector from an earlier runtime is still registered at Cloudflare Edge | Wait briefly for the stale connector registration to expire, then retry `scripts/attach.sh` |
| HTTP 429 on Colab SSH | Colab allows only one SSH session per runtime | Close the competing SSH session or run the provisioning payload through the existing bridge session |
| Chrome tab crashes (`Aw, Snap!`) | Container `/dev/shm` is too small (often 64 MB) | Ensure `--disable-dev-shm-usage` is in the Chrome command (included in the default Chrome preset) |
| Empty desktop on attach | The GUI app exited (`--exit-with-children=yes` ended `:100`) | Run `scripts/attach.sh --provider <p>`, which detects `:100` is missing and restarts it from `/etc/get-remote-ui/session.env` |
| Window cannot be moved or resized | No window manager is running | Re-provision with `--with-wm` to install and start `openbox` |
| No sound with `--with-audio` | PulseAudio in a container without `logind` / `XDG_RUNTIME_DIR` (**unverified**) | Check `xpra info` for speaker/microphone status and PulseAudio logs in `~/.xpra/` on the runtime |
