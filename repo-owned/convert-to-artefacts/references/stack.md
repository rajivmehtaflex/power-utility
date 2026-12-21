# From a prompt to an executable stack

## Decide by output

Translate the brief into stages. For each stage identify the smallest capability that must work and where it runs. Include authoring, conversion, build, preview, verification, packaging and handoff. A user can describe the result without knowing any utility names. Prefer compatible tools that already exist. A visual adjective such as “cinematic” describes a quality goal, not a request to install a suite.

| Requested result | First choice when starting fresh | Add only for a concrete need | What proves readiness |
| --- | --- | --- | --- |
| Simple static UI or mockup | Existing design tools or HTML, CSS and optional JavaScript | Browser, fonts and a local server if required for preview. A static file may need no build tools. | Render the intended layout at two sizes. Check a key control if interactive. |
| Web app or 2D game | Project runtime and lockfile manager, or plain browser code and Canvas | Bundler for modules, test browser for automation, audio tools for custom sounds | Serve locally, trigger an action and verify the resulting state. |
| Interactive 3D on the web | Three.js in the browser, using existing dependencies or a small module-based project | A compatible JavaScript runtime and package manager for a build, Vite if helpful, Playwright and a browser for automated checks | The target browser renders a lit mesh and responds to input. |
| Model, environment, baked textures or offline frames | Headless Blender and its bundled Python when procedural creation is appropriate | Exporter, texture conversion, compatible compute backend or fonts only as needed | Reopen a small export or render and inspect one frame. |
| Custom art plus browser interaction | Blender produces a GLB. Three.js loads it in a browser. | Compression and matching decoders only when the delivery budget requires them | Load the actual GLB, verify scale, materials, camera and input in the browser. |
| Engine-based game | Reuse the project engine, or consider Godot for a new standalone project | Matching export templates, platform SDK, compilers or native libraries only for the chosen build | Run the smallest scene, exercise input and open the exported target where possible. |
| Edit, transcode or assemble existing footage | FFmpeg and FFprobe, or a compatible editor already present | Specific encoders, audio processing, fonts and subtitle support as required | Encode and decode a short sample with the requested tracks, dimensions and codec. |
| Original cinematic 3D film | Blender for authored shots, FFmpeg and FFprobe for assembly and verification | Audio mixer, fonts, compositing or a GPU backend as the shots require | Render a difficult frame and short motion sample, encode, then inspect playback and sync. |
| Native app or platform-specific build | Existing target toolchain | A separate compatible builder or test device when the VM cannot run the target SDK | Build and launch on the appropriate target. Label any target-only checks pending. |

## Blender, Three.js or both?

- A configurator that rotates an existing model usually needs a browser renderer. Inspect the supplied model before adding a 3D authoring tool.
- A turntable movie or standalone model usually needs offline asset work. Skip browser dependencies if there is no web viewer.
- An original 3D product viewer may need both. Finish a simple export-to-viewer test before detailed modeling. If the entire scene is simple procedural geometry, build it directly in the viewer.
- A Linux server can build or serve web files. The viewer's browser draws the interactive scene. A CPU-only server can serve a GPU-capable client. A browser running on the VM for automation is a separate graphics target. Verify each claimed target separately.
- If two feasible routes produce materially different outcomes, use the question tool to explain the difference in user terms (e.g. a movie versus an interactive orbit). If only the implementation differs and the user delegated it, choose and document the smaller compatible route.

## Turn each stage into checks

Derive a concrete checklist, including command-line utilities, per requirement. Use project manifests, lockfiles, documented build commands, import/export settings and the requested file formats. Examples below are candidates, never a universal installation list.

- **Setup and shell** — Determine the actual shell, package manager, path and configured tool versions. Check Git and Git LFS only for required repository operations, archive tools for the selected bundle, and network transfer and checksum tools only for authorized downloads.
- **Code** — Select the project's existing runtime and package manager. Verify module resolution from the actual workspace, local build/test binaries and runtime compatibility. Add compilers, development headers, build tools or Python environments only for dependencies that need them. Test Blender's Python separately from the system interpreter.
- **Preview** — Check the browser binary or managed browser cache, required shared libraries, requested font families, display or headless backend, and graphics capabilities of the process doing the rendering. A virtual display does not supply a GPU.
- **Media** — Identify required readers, writers, encoders, decoders, audio tracks, color and subtitle features. A tool's presence does not establish codec support. Use a small representative file before a long batch.
- **Release** — Identify export presets, SDKs, archive utilities, inspection tools and the target viewer. Keep release credentials and publishing outside the dependency plan.

Example decision for a browser-only 3D viewer with a supplied GLB on a Linux VM: inspect the web project, local Three.js module, browser access and a local server. If the existing build works and the model loads, skip Blender, FFmpeg and driver installation. A later request for custom geometry or a trailer reopens just those stages.
