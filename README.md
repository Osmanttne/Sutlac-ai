# Sütlaç ai

A real cat named Sütlaç (say *sewt-laach*, like the Turkish rice pudding), living on the Windows desktop with a small AI that runs entirely on your own PC.

![Sütlaç walks across a desktop, jumps onto a window, gets petted, answers a typed and a spoken message, and falls asleep](docs/demo.gif)

## What she does

- **Wanders** along the taskbar, jumps onto your windows, rides them when you drag them, naps, stretches and gets the zoomies
- **Reacts** to petting, being picked up and being dropped (she sulks)
- **Chats**: click her and type. Small talk gets a cat's answer; real questions get a straight one
- **Listens**: press the ball of yarn and talk. Your words appear as she makes them out
- **Remembers** what you tell her, such as your name and what you like
- **Meows** once when she has finished answering. She never speaks

## Install

You need Windows 10 or 11 (64-bit), about 2.5 GB of disk space and 8 GB of memory or more. No graphics card is needed.

```powershell
git clone https://github.com/Osmanttne/Sutlac-ai.git
cd Sutlac-ai
powershell -ExecutionPolicy RemoteSigned -File setup.ps1
```

Setup downloads the AI models (2.3 GB) and the program that runs them, checks them, and adds **Sütlaç ai** to the Start menu. Use `git clone` rather than "Download ZIP": Windows blocks scripts that come from a downloaded ZIP.

To remove her, choose Quit from the tray icon, then delete this folder and the Start menu shortcut.

## Things to say

| Say | She will |
|---|---|
| come here, walk around, stay | come to the mouse, wander, stay put |
| jump, zoomies, nap | jump onto a window, run about, sleep |
| stretch, loaf, paw, sniff, hunt | strike the pose |
| my name is ..., remember that ... | remember it |
| forget everything | forget it all |
| quiet, meow | stop meowing, meow |

Right-click the tray icon for more: size, feeding, wandering on or off, and Quit.

## Privacy

Everything you type or say stays on your PC; only setup uses the internet. The microphone is on only after you press the ball, and recordings are never saved. She sees where your windows are, never their titles or contents. What she remembers is in `memory.json`, a plain text file.

## Good to know

- The model is small. In our test of 48 simple questions it got about 9 in 10 right, and it sounds just as sure when it is wrong. Do not rely on it for anything important.
- She uses about 2 GB of memory while chatting, plus about 1.3 GB while listening, and gives it back after two quiet minutes.
- English works best. Turkish is hit and miss.

## Make her your own

- `prompts/personality.txt` and `prompts/examples.txt`: who she is and how she talks. Examples are pairs of lines (you, then the cat) with a blank line between pairs.
- `prompts/helpful.txt`: how she answers real questions
- `settings.json` (made on first use): `"human": "Ada"` tells her your name for good

## How it is built

PowerShell and WPF, which come with Windows, so there is nothing to compile.

| Where | What |
|---|---|
| `sutlac.ps1` | starts her, the tray menu, and what happens every tick |
| `src/brain.ps1` | moods, orders, memory rules, sums; no window or model needed |
| `src/mind.ps1` | runs the chat model and keeps `memory.json` |
| `src/voice.ps1` | the meow and the microphone |
| `src/window.ps1`, `src/pictures.ps1` | the window, the talk menu, her animation frames |
| `src/roam.ps1`, `src/chat.ps1` | walking and perching; talking |
| `art/source`, `art/frames` | the drawings, and the frames made from them by `node tools/draw-moves.cjs` |
| `tools/` | also makes the GIF above: `make-demo.ps1`, then `make-gif.cjs` |
| `tests/` | `powershell -ExecutionPolicy RemoteSigned -File tests\run.ps1`; `smart.ps1` counts how many questions a model gets right |

Errors go to `sutlac.log`. Save `.ps1` files as "UTF-8 with BOM", or Windows PowerShell garbles the Turkish letters.

## Credits

- Chat: [Qwen3.5-2B](https://huggingface.co/unsloth/Qwen3.5-2B-GGUF). Hearing: [Qwen3-ASR-0.6B](https://huggingface.co/ggml-org/Qwen3-ASR-0.6B-GGUF). Both Apache 2.0.
- Models run on [llama.cpp](https://github.com/ggml-org/llama.cpp), using the signed build that ships with [Ollama](https://github.com/ollama/ollama)
- Meow made with [ElevenLabs](https://elevenlabs.io)
