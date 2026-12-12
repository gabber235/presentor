# Agent logos

The tour shows the logos of three AI agents. Each file here is the official vector, downloaded unchanged from its owner's own servers on 2026-12-12. The logos are trademarks of their owners and are shown only to name the agents a deck can be made with.

| File | Shows | Source |
| --- | --- | --- |
| `claude.svg` | Claude, by Anthropic | https://claude.ai/favicon.svg |
| `openai.svg` | OpenAI Codex, by OpenAI: the OpenAI Blossom (black), from OpenAI's logo pack | https://openai.com/brand/ (pack: https://cdn.openai.com/brand/openai-logos.zip, `OpenAI-logos/SVGs/OAI_OpenAI-Blossom_Black.svg`) |
| `gemini.svg` | Gemini, by Google: the Gemini sparkle | https://www.gstatic.com/lamda/images/gemini_sparkle_v002_d4735304ff6292a690345.svg |

On a dark slide the Blossom is drawn white, as the pack's `OAI_OpenAI-Blossom_White.svg` (the same shape) is. `lib/logo_data.dart` holds the path data of these files for drawing; `test/logos_test.dart` checks that it still matches them.
