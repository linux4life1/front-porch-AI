# CPU character voice creation

The app runs `fpai_voice_creator` from its own bundle. The worker loads one verified model and creates one reference WAV per process. It exits after every take, which frees model memory and lets the host interrupt it during load and inference. The worker uses up to 12 inference threads, reserving a quarter of available CPUs (at least one on multicore systems), and never downloads models. The desktop and hosted clients use the same host install and inference services. ZONOS3 embeds and auditions the reference separately.

Build with CMake and Ninja or Visual Studio:

```sh
cmake -S native/voice_creator -B build/voice-creator -DCMAKE_BUILD_TYPE=Release
cmake --build build/voice-creator --config Release --target fpai_voice_creator
```

On Linux and Windows the ZONOS3 package build also builds the worker. You can use an explicit local build with `FPAI_BUILD_VOICE_CREATOR=ON` or a previously built worker and notices with `FPAI_VOICE_CREATOR_BUNDLE_DIR`. On macOS the existing ZONOS3 build phase builds and signs both architecture slices of the worker. The app reports unavailable when the bundle lacks either the designer or the renderer's draft-audition entry point.

The worker accepts the fixed provider name and verified model path as arguments. Standard input begins with little-endian `FVC1`, seed and description length as three 32-bit words, followed by at most 1,024 UTF-8 bytes. Protocol version 2 requires the parent to flush the complete frame and keep stdin open until the worker exits. EOF or trailing input terminates generation immediately, including on parent death. Standard output is `FVC1`, a 32-bit WAV length, and 1–30 seconds of mono 24 kHz PCM16. Nonzero exit indicates failure and returns diagnostics on standard error. `--version` probes availability and `--capacity <directory>` returns available memory and disk bytes before the parent begins a download or inference.

The runtime source is [audio.cpp v0.9.7](https://github.com/0xShug0/audio.cpp/tree/b913f2e4cfc731eb97712af5545d80f3dbd68cad). The host pins and verifies both [converted model artifacts](https://huggingface.co/audio-cpp/audio.cpp-gguf/tree/680397a54fcb7164b8bbcbb6c124b15f225f0806). The original checkpoints and codecs are [MOSS-VoiceGenerator](https://huggingface.co/OpenMOSS-Team/MOSS-VoiceGenerator), [MOSS-Audio-Tokenizer](https://huggingface.co/OpenMOSS-Team/MOSS-Audio-Tokenizer), and [Qwen3-TTS VoiceDesign](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign). The installer includes the runtime dependency notices and downloads model weights separately through Voice & Media or the editor.

For the reference sentence, MOSS uses audio temperature 1.3, text temperature 1.5, audio top-p 0.6, top-k 50, repetition penalty 1.1 and a 52–375 frame window. Qwen uses temperature 0.9, top-p 1.0, top-k 50, repetition penalty 1.05 and at most 375 tokens. Both use a seed in the signed 32-bit range accepted by the MOSS adapter. The app retains the provider, model revision, seed and reference script with a successfully saved generated voice.
