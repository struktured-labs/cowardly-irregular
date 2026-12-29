# Offline export readiness for #1186

Source review of `01245ab52` on 2026-12-29. No console preset, console SDK or device run. The five entries in [export_presets.cfg](../../export_presets.cfg) cover Linux, Windows, macOS, web and Android.

**A new native preset would inherit desktop behavior.** The game provides authored dialogue when a server is unavailable, but the default desktop startup still attempts contact. A successful boot without connectivity would miss that distinction.

## Where contact can start

| Trigger | Path through the code | What an offline build must verify |
| --- | --- | --- |
| Fresh profile | [LLMContext](../../src/llm/LLMContext.gd) allows a full native build outside Android. [LLMService](../../src/llm/LLMService.gd) creates HTTPBackend. Its [ready callback](../../src/llm/HTTPBackend.gd) starts a probe unless the platform gate prevents it or the browser toggle is waiting. | Zero probes, including on localhost. Turning dialogue off alone does not prevent a desktop probe. |
| Settings carried over from desktop | [SaveSystem](../../src/save/SaveSystem.gd) loads settings before the services in [autoload order](../../project.godot). The non-web branch restores server paths, custom endpoint fields and live voice. LLMService can start [LocalModelServer](../../src/llm/LocalModelServer.gd) when a local model is configured. | No server process, no model lookup and no use of saved credentials. |
| Live voice previously enabled | [VoiceService](../../src/llm/VoiceService.gd) chooses its backend using the web flag and the saved toggle independently of LLM availability. [HTTPTTSBackend](../../src/llm/HTTPTTSBackend.gd) probes the voice list when added to the tree. | Use NullTTSBackend at startup and after applying settings. Keep prerecorded clips available. |
| Settings and rule editing | [SettingsMenu](../../src/ui/SettingsMenu.gd) and [RuleComposer](../../src/llm/RuleComposer.gd) consult separate capability checks for server controls and dynamic dialogue. | Hide unavailable controls. Verify authored dialogue and manual rule editing still work. |

## Acceptance checks for a future preset

1. Exercise the platform decision with a synthetic offline feature before wiring a preset. Check server reachability, dialogue availability, the dialogue default and voice backend selection separately. Preserve current desktop, browser, Android and demo behavior.
2. Test both a fresh isolated profile and a synthetic settings file with all optional services enabled. Use fake endpoints, dummy values and a process recorder. Keep real profiles and credentials out of the fixture.
3. Record attempts at the request and process boundaries. Check boot, settings reload, a conversation, a voiced encounter and resume. Require zero attempts and verify that the authored lines actually appear. Include a desktop control that reaches the recorders.
4. Start with the existing [TV probe](../../test/unit/test_the_tv_does_not_probe_for_a_server.gd), [voice fallback](../../test/unit/test_voice_service_degrades_to_null_and_never_blocks.gd) and [local model](../../test/unit/test_a_weak_box_starts_its_own_local_model.gd) tests. A device boot and suspend/resume check remain open.
