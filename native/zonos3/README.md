# ZONOS3 native feasibility probe

This is the first implementation step for ZONOS3 speech on Rawhide. The probe runs the model and audio device in one Linux x86-64 process. To establish that boundary, the executable installs a Linux seccomp filter before model loading. It denies process creation and program execution while allowing worker threads. An independent PulseAudio or PipeWire monitor captures the device's output. The probe has no application settings or card registration.

## Build and run

Prerequisites are a C++20 compiler, CMake, Ninja, Git, curl, and a working PulseAudio/PipeWire audio session with `pactl` and `parec`. Build from the repository root with `native/zonos3/build-probe.sh /path/to/build`. It pins audio.cpp `2d58fb251e4eb396f2b07f25c60d2fde16cd633c` and miniaudio `0.11.23`, and embeds only the ZONOS3 family. The checked-in audio.cpp patch accepts a 192-float speaker embedding and checks cancellation on generation rows. The build disables the optional Rust text normalizer. Validate release candidates on the Ubuntu 22.04 build baseline.

Download the four GGUFs listed in [models.sha256](models.sha256) from Zyphra's [pinned model revision](https://huggingface.co/Zyphra/ZONOS3-Mini/tree/2921b8821772b0bd10a04456863d21abf9d2f283/gguf) into a single folder. Run `sha256sum --check /path/to/repo/native/zonos3/models.sha256` from that folder. Use two recordings you are authorized to test as inputs, each mono PCM, 1–30 seconds.

```sh
python3 native/zonos3/monitor-probe.py \
  /path/to/build/bin/zonos3-probe \
  /path/to/models/backbone-ptq.gguf /path/to/models/steer.gguf \
  /path/to/neutral.wav /path/to/another-voice.wav /path/to/evidence
```

The monitor makes and later removes its own null sink. It leaves the user's default device alone. The output includes two-speaker cancellation and recovery checks, matching PCM/WAV renders, seven regional audition WAVs, warm native timing CSV, raw monitor audio and its timing summary. It uses seed 42 and does not install voices in Rawhide. The `--device-only` option rechecks device playback, queued Stop and fresh-owner recovery.

The optional `steering_oracle.cpp` builds against the upstream ZONOS3 native core at `aaa1a9887046592759f950d60931141ff759a5ed` and compares the probe's 192-float vectors with Zyphra's resolver. Compile with the pinned source's `servers/ggml/src` and `servers/ggml/ggml/include` headers, then link its `libzonos3.a`, `libzonos3-text.a` and ggml libraries. Run it with the backbone path, steering bundle path and probe output folder.

## Reference-host results

On a Ryzen 9 5900X with four inference threads, 30 warm requests at Off, Irish +2 and Australian +2 had native first-PCM p50/p95 of **192/218 ms** and native completion RTF p50/p95 of **0.24/0.26**. First non-silent monitor blocks for Off/Irish/Australian arrived in **650/615/530 ms**. Queue Stop was detected within the next observed monitor period, whose median was **21 ms**. Warm worker interruption returned within **18 ms** and a fresh voice request produced audio. Peak process RSS was approximately **1.63 GiB**. These are lab probe measures on the reference Linux host. They do not qualify the packaged app, browser path or constrained machine.

| Regional English direction | Bundle | Matched independent upstream embedding oracle | Produced distinct mono WAV/PCM |
|---|---|---|---|
| Irish | `accents_en.irish` | Yes | Yes |
| Australian | `accents_en.australian` | Yes | Yes |
| British (England) | `accents_en.british` | Yes | Yes |
| American (North America) | `accents_en.american` | Yes | Yes |
| Scottish | `accents_en.scottish` | Yes | Yes |
| Indian English | `accents_en.indian` | Yes | Yes |
| Welsh | `accents_en.welsh` | Yes | Yes |

Each +2.0 run used the same calibration text and base speaker. The float vectors matched the independent oracle exactly for all seven. PCM/WAV agreement within the probe uses a float tolerance of `0.0001`. An unsteered run returned to the same samples after another speaker and the cancellation tests. ZONOS3 Studio describes American as the reverse British direction, and describes Welsh as slightly slowing speech. This probe verifies the raw embedding operation. It does not apply the auxiliary Studio timing adjustments. [Zyphra accent documentation](https://github.com/Zyphra/ZONOS3-Mini/blob/aaa1a9887046592759f950d60931141ff759a5ed/docs/guide.md#regional-english-accents)

The native runtime inputs remain separate downloads. audio.cpp is Apache-2.0, the adapted regional steering transform follows Zyphra's MIT-licensed resolver, and miniaudio offers MIT-0. Zyphra publishes these model files as Apache-2.0. No reference voice files are redistributed by the probe. Preserve the upstream notices when packaging the runtime.

## Rawhide integration

Release builds bundle a CPU-only ZONOS3 bridge for Linux x64, Windows x64, and macOS (Apple Silicon and Intel). The x64 runtime checks for AVX2, BMI2, FMA, F16C, SSE4.2, and operating-system AVX support before loading model weights. Apple Silicon uses Arm64 CPU kernels. The companion web app uses the runtime installed on its desktop host.

All three builds use the pinned sources in [CMakeLists.txt](CMakeLists.txt). The app bundles the bridge and its third-party notices. Linux installs the library under `lib/`. The DEB, RPM, and AUR packages declare the system OpenMP runtime. AppImage and tarball users need the distro package `libgomp1` on Debian/Ubuntu or `libgomp` on Fedora and Arch. Windows places the DLL alongside the executable and uses the app's existing VC++ redistributable. Xcode builds the requested macOS architectures separately, combines the slices in `Contents/Frameworks`, and ad-hoc signs the dylib before Xcode signs the app. The release and nightly workflows apply their usual Developer ID signing and notarization.

For a local app build, set `FPAI_BUILD_ZONOS3=ON` before configuring Flutter. Linux and Windows can also stage a matching prebuilt CMake `bin/` directory with `FPAI_ZONOS3_BUNDLE_DIR`. On macOS, set `FPAI_BUILD_ZONOS3=ON` when invoking Flutter or Xcode. Each developer's toolchain should match the oldest deployment system when producing redistributable binaries.

For a native ABI check, configure this directory with CMake in Release mode and build `zonos3-smoke`. Run `fetch-smoke-pack.py <pack-directory>` with Python 3.12, then run `bin/zonos3-smoke <pack-directory>` (use `.exe` on Windows). The smoke test validates streamed PCM, both released accent directions, cancellation and recovery, and speaker preparation and reuse. Pass `--device` with a real or monitored audio output. The Linux latency probe and monitor above are available separately.

Select **ZONOS3 Mini** in Text-to-Speech and install its model pack. Its four GGUF files and two curated voice embeddings download from the same pinned revision and undergo size and SHA-256 verification before activation. An otherwise verified pack that loses its steering vectors can still play neutral speech. The pack is approximately 1.16 GB. The model files live in a revisioned subdirectory of the configured models directory.

### Supported playback accents

The pinned `steer.gguf` lists 15 accent presets. The CPU runtime accepts all 14 that use a single raw speaker direction.

| Set | Preset IDs | Initial strength |
| --- | --- | --- |
| `accents_en` | `irish`, `australian`, `british`, `american`, `scottish`, `welsh`, `indian` | 1.5× |
| `accents_l1` | `hin` Hindi, `spa` Spanish, `fra` French, `por` Portuguese, `deu` German, `vie` Vietnamese, `pol` Polish | 0.5× |

These controls steer English speech. The [upstream guide](https://github.com/Zyphra/ZONOS3-Mini/blob/aaa1a9887046592759f950d60931141ff759a5ed/docs/guide.md#speaker-embedding-accents) describes Mandarin as a combined speaker and hidden-state preset. The delivery extension handles a single attention source and does not implement that combined accent. Japanese and Korean need separate adapters. MOSS and Qwen accept freeform accent descriptions independently during voice design.

Character and scenario cards keep the same extension format. Choices run from 0.5× through 3.0× in 0.5 steps. The last two are advanced values beyond the preset range. Changing sets resets strength to the new default. Higher strengths can alter identity, cut off speech or cause silence. Lower the dose or turn steering off if a reference reacts poorly. Off keeps the base voice's accent. A private group member can change its setting without updating the library card. The card extension contains an accent ID and strength. Existing importers can preserve it as opaque card metadata. Desktop output uses an in-process device; the authenticated PWA streams mono PCM from the same host and schedules it locally. A card can also import a 1–30 second, 16-bit PCM WAV. Rawhide prepares the voice in-process and retains the WAV and embedding on the host. The card stores the local voice ID. Desktop playback and browser requests share one ZONOS3 synthesis worker. The worker has a bounded audio queue and cooperatively cancels on Stop or a newer request. Each browser document owns the audio it has already received. Its Stop control, navigation away or a newer local speech action clears its scheduled Web Audio buffers.

### Expressive playback

The optional `fpai_zonos3_directed` entry point extends ABI 2. Existing start and embedding entry points request a neutral delivery. The Dart client can also use older libraries, where it omits the delivery control. See [Expressive speech](../../docs/expressive-speech.md) for examples and limits.

Speaker and accent selection still use the 192-float embedding. Independently, the runtime validates delivery, emotion and emphasis directions in the pinned steering bundle. It scales one 1024-float vector and supplies it as an in-memory input artifact. The audio.cpp patch adds this vector to the layer 9 attention output before Full AttnRes scores source 19 during decode. Both decoding slots get the same control. Every request starts with a fresh vector or zeros, including after cancellation. Whisper playback also tapers the output level. Tempo and emotions use the model control alone.

The smoke test reuses a saved speaker, checks slow and fast delivery and neutral recovery, then exercises preset playback. Run it in a disposable model directory because the probe creates a synthetic reference entry. It measures signal changes and reset behavior. Listening is still needed to judge naturalness.
