# Tests deleted in the codebase-half refactor

Only source files that stayed deleted are listed; golden image/json data is not a test file. Each row names the junk category and quotes a line from the file.

1341 files, 189560 non-blank lines (AGPL headers excluded).

| File | Lines | Category | Proof (quoted from the file) | Rule now held by |
|---|---:|---|---|---|
| `test/golden/card/character_card_golden_test.dart` | 33 | golden pixel | `test('V2.5 card with realism extensions serializes to a stable shape', () {` | deleted with the golden baseline |
| `test/golden/chargen/char_macro_golden_test.dart` | 108 | golden pixel | `test('single-word name replaced, case-insensitive', () {` | deleted with the golden baseline |
| `test/golden/creator/creator_engine_golden_test.dart` | 280 | golden pixel | `test('save writes the card (with realism seeding) to the repository '` | deleted with the golden baseline |
| `test/golden/emotion/emotion_labels_golden_test.dart` | 29 | golden pixel | `test('standard labels + emoji + ring color are stable', () {` | deleted with the golden baseline |
| `test/golden/golden_harness.dart` | 103 | golden pixel | `final expected = _normalize(file.readAsStringSync());` | deleted with the golden baseline |
| `test/golden/needs/needs_sim_golden_test.dart` | 43 | golden pixel | `test('need step thresholds across the full 0..100 range', () {` | deleted with the golden baseline |
| `test/golden/realism/eval_extract_golden_test.dart` | 45 | golden pixel | `test('extractJsonInt across representative inputs', () {` | deleted with the golden baseline |
| `test/golden/stoop_comments/stoop_comments_golden_test.dart` | 268 | golden pixel | `testWidgets("Discussion — guest", (tester) async {` | deleted with the golden baseline |
| `test/golden/support/creator_test_support.dart` | 27 | golden pixel | `(no assertion line)` | deleted with the golden baseline |
| `test/golden/support/fakes_services.dart` | 112 | golden pixel | `class FakeKoboldService extends ChangeNotifier implements KoboldService {` | deleted with the golden baseline |
| `test/golden/support/fakes_storage.dart` | 115 | golden pixel | `(no assertion line)` | deleted with the golden baseline |
| `test/golden/support/fakes.dart` | 1029 | golden pixel | `(no assertion line)` | deleted with the golden baseline |
| `test/golden/support/golden_app.dart` | 113 | golden pixel | `matchesGoldenFile('_goldens/$group/$name.$mode.png'),` | deleted with the golden baseline |
| `test/golden/widget/chat_golden_test.dart` | 165 | golden pixel | `testWidgets('MessageBubble — user message', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/chat_overlays_golden_test.dart` | 174 | golden pixel | `testWidgets('GenerationStatusBar — idle', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/creator_greetings_golden_test.dart` | 92 | golden pixel | `testWidgets('GreetingsStep — at rest, a steer typed', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/creator_profile_golden_test.dart` | 148 | golden pixel | `testWidgets('ProfileStep — at rest', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/creator_steps_golden_test.dart` | 159 | golden pixel | `testWidgets('ModeSelectStep — three mode cards', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/creator_steps_remaining_golden_test.dart` | 201 | golden pixel | `testWidgets('SetupStep — openRouter backend (remote model section)', (` | deleted with the golden baseline |
| `test/golden/widget/dialogs_golden_test.dart` | 96 | golden pixel | `testWidgets('ByafImportDialog — seeded preview', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/dialogs_more_golden_test.dart` | 193 | golden pixel | `testWidgets('ExportPersonaDialog — 2 seeded personas', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/dialogs_remaining_golden_test.dart` | 273 | golden pixel | `testWidgets('KoboldLogDialog — kobold backend, stopped', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/group_editor_golden_test.dart` | 170 | golden pixel | `testWidgets('Edit group, Details tab', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/group_sidebar_parity_golden_test.dart` | 338 | golden pixel | `testWidgets(` | deleted with the golden baseline |
| `test/golden/widget/home_golden_test.dart` | 162 | golden pixel | `testWidgets('CharacterCardGrid — empty library', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/home_library_gestures_golden_test.dart` | 214 | golden pixel | `testWidgets('a box over the grid', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/kobold_launch_controls_golden_test.dart` | 112 | golden pixel | `testWidgets('graphics memory control in its three states, and the cache '` | deleted with the golden baseline |
| `test/golden/widget/leaf_animated_golden_test.dart` | 152 | golden pixel | `testWidgets('AnimatedEvalPill — frozen at pulse value 0.5', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/leaf_widgets_golden_test.dart` | 252 | golden pixel | `testWidgets('SettingsMenuItem — icon + label', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/leaf_widgets_remaining_golden_test.dart` | 224 | golden pixel | `testWidgets('AppTextField — label + hint, no controller', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/manual_creator_steps_golden_test.dart` | 135 | golden pixel | `testWidgets('CreateCharacterPage — step 1 Personality', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/milestone_card_golden_test.dart` | 105 | golden pixel | `testWidgets('milestone card — new boon', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/needs_bar_golden_test.dart` | 68 | golden pixel | `testWidgets('NeedsBar — healthy value', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/pages_golden_test.dart` | 109 | golden pixel | `testWidgets('CreateCharacterPage — step 0 Identity at rest', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/planner_preview_golden_test.dart` | 101 | golden pixel | `testWidgets('Calendar — today hold under the date', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/settings_tabs_golden_test.dart` | 109 | golden pixel | `testWidgets('General, Appearance and Generation render on wide and phone', (` | deleted with the golden baseline |
| `test/golden/widget/sidebar_golden_test.dart` | 466 | golden pixel | `testWidgets('TimeStrip — evening, day 3', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/sidebar_nav_golden_test.dart` | 82 | golden pixel | `testWidgets('Sidebar — Home selected (index 0)', (tester) async {` | deleted with the golden baseline |
| `test/golden/widget/v2_presence_golden_test.dart` | 149 | golden pixel | `testWidgets('Chat — With you', (tester) async {` | deleted with the golden baseline |
| `test/hygiene/chat_service_api_manifest_test.dart` | 662 | source-grep | `final names = (jsonDecode(file.readAsStringSync()) as List).cast<String>();` | source-grep-as-proof |
| `test/hygiene/chat_service_field_bag_ratchet_test.dart` | 94 | source-grep | `test('ChatService fields only ever shrink', () {` | source-grep-as-proof |
| `test/hygiene/clock_key_write_sites_ratchet_test.dart` | 269 | source-grep | `_scanKeyWrites(DartSource(file, src));` | source-grep-as-proof |
| `test/hygiene/clock_write_sites_ratchet_test.dart` | 162 | source-grep | `_Scan _scanInline(String src) => _Scan()..add(DartSource('inline.dart', src));` | source-grep-as-proof |
| `test/hygiene/clock_writer_reach_ratchet_test.dart` | 40 | source-grep | `: DartSource(path, source).hits(_writerApi);` | source-grep-as-proof |
| `test/hygiene/dead_surface_test.dart` | 126 | source-grep | `final source = entity.readAsStringSync();` | source-grep-as-proof |
| `test/hygiene/e2e_support_has_no_assertions_test.dart` | 78 | source-grep | `final src = f.readAsStringSync();` | source-grep-as-proof |
| `test/hygiene/generated_dart_size_test.dart` | 126 | source-grep | `).hasMatch(buildConfig.readAsStringSync()),` | source-grep-as-proof |
| `test/hygiene/god_file_ratchet_test.dart` | 112 | source-grep | `final baseline = (jsonDecode(baselineFile.readAsStringSync()) as Map)` | source-grep-as-proof |
| `test/hygiene/golden_tag_location_test.dart` | 46 | source-grep | `if (!tagged.hasMatch(entity.readAsStringSync())) continue;` | source-grep-as-proof |
| `test/hygiene/group_card_field_parity_test.dart` | 1151 | source-grep | `return _readTs(File(path).readAsStringSync());` | source-grep-as-proof |
| `test/hygiene/live_database_reads_test.dart` | 90 | source-grep | `final source = DartSource('forms.dart', _forms);` | source-grep-as-proof |
| `test/hygiene/macos_find_menu_test.dart` | 22 | source-grep | `final text = xib.readAsStringSync();` | source-grep-as-proof |
| `test/hygiene/needs_gate_ratchet_test.dart` | 161 | source-grep | `test('the Needs gate is defined once, in the Needs pass', () {` | source-grep-as-proof |
| `test/hygiene/one_ui_parity_test.dart` | 1239 | source-grep | `String _read(String path) => File(path).readAsStringSync();` | source-grep-as-proof |
| `test/hygiene/part_file_ratchet_test.dart` | 139 | source-grep | `final source = DartSource('fixture.dart', _fixture);` | source-grep-as-proof |
| `test/hygiene/phone_e2e_rules_protected_test.dart` | 37 | source-grep | `).readAsStringSync();` | source-grep-as-proof |
| `test/hygiene/picker_calls_guarded_test.dart` | 89 | source-grep | `test('every file window in lib/ opens through GuardedPicker', () {` | source-grep-as-proof |
| `test/hygiene/raw_colors_ratchet_test.dart` | 267 | source-grep | `final source = DartSource('layouts.dart', _layouts);` | source-grep-as-proof |
| `test/hygiene/raw_dialogs_ratchet_test.dart` | 139 | source-grep | `final source = DartSource('forms.dart', _forms);` | source-grep-as-proof |
| `test/hygiene/rawhide_notes_test.dart` | 111 | source-grep | `test('one heading, and it is "$kHeading"', () {` | source-grep-as-proof |
| `test/hygiene/realism_gate_ratchet_test.dart` | 195 | source-grep | `test('the Realism gate is defined once, with no setter', () {` | source-grep-as-proof |
| `test/hygiene/settings_parity_manifest_test.dart` | 47 | source-grep | `jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;` | source-grep-as-proof |
| `test/services/backporch/http_stoop_comments_client_test.dart` | 108 | E2E pin | `final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_asset_cache_test.dart` | 66 | E2E pin | `test('tiles ask for the hub thumb variant, the card page the original', () {` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_card_completeness_test.dart` | 94 | E2E pin | `test('flags solo shell with only system_prompt', () {` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_card_stats_test.dart` | 68 | E2E pin | `test('parses a cardStats frame and tolerates missing fields', () {` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_card_world_test.dart` | 74 | E2E pin | `test('StoopCard parses a WORLD card and exposes isWorld', () {` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_message_parse_test.dart` | 54 | E2E pin | `test('canonical camelCase SYSTEM notice', () {` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_report_gate_test.dart` | 40 | E2E pin | `test('unsigned and unverified accounts cannot report', () {` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_socket_auth_test.dart` | 63 | E2E pin | `server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_socket_keepalive_test.dart` | 65 | E2E pin | `server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/backporch/stoop_verification_test.dart` | 130 | E2E pin | `test('gold, blue, and silver pass through', () {` | integration_test/stoop_test.dart (comment gate kept) |
| `test/services/caption/smolvlm_golden_fixtures.dart` | 59 | fake pipeline | `(no assertion line)` | fake caption pipeline |
| `test/services/caption/smolvlm_pipeline_test.dart` | 144 | fake pipeline | `).readAsStringSync(),` | fake caption pipeline |
| `test/services/grpc/draw_things_seed_test.dart` | 29 | stub client | `test('-1 is randomised, never the fixed 0', () {` | stub client |
| `test/services/grpc/dt_fpzip_lookup_test.dart` | 31 | stub client | `test('a flutter run executable still finds tools/fpzip', () async {` | stub client |
| `test/services/grpc/dt_local_loras_test.dart` | 60 | stub client | `test('local Models folder lists LoRA weights that exist', () async {` | stub client |
| `test/services/grpc/dt_lora_catalog_test.dart` | 128 | stub client | `test('echo names take the catalog version and keep catalog-only files', () {` | stub client |
| `test/services/grpc/dt_lora_filter_speed_test.dart` | 278 | stub client | `test('on random catalogs with folders, blanks and repeats', () {` | stub client |
| `test/services/grpc/dt_lora_visibility_test.dart` | 238 | stub client | `test(` | stub client |
| `test/services/grpc/dt_native_live_test.dart` | 30 | stub client | `test(` | stub client |
| `test/services/grpc/dt_native_test.dart` | 345 | stub client | `test('EchoRequest("models") bytes match', () {` | stub client |
| `test/services/image/catalog_family_test.dart` | 163 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/city96_test_loader.dart` | 21 | fake HTTP | `(no assertion line)` | fake HTTP stand-in server |
| `test/services/image/city96_test_probe.dart` | 108 | fake HTTP | `(no assertion line)` | fake HTTP stand-in server |
| `test/services/image/city96_windows_real_test.dart` | 211 | fake HTTP | `expect(loader.readAsStringSync(), '# patched\n');` | fake HTTP stand-in server |
| `test/services/image/city96_windows_test.dart` | 756 | fake HTTP | `test('this user, the system and its administrators do not', () {` | fake HTTP stand-in server |
| `test/services/image/civitai_base_filter_test.dart` | 169 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/civitai_bases_parity_test.dart` | 39 | fake HTTP | `).readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/civitai_bases_test.dart` | 30 | fake HTTP | `test('the base picker lists image families and skips video', () {` | fake HTTP stand-in server |
| `test/services/image/civitai_client_test.dart` | 136 | fake HTTP | `test('a path escape is refused and does not leave the models root', () {` | fake HTTP stand-in server |
| `test/services/image/civitai_credentials_errors_test.dart` | 50 | fake HTTP | `test('a key store that cannot be read is an error, never "no key"', () async {` | fake HTTP stand-in server |
| `test/services/image/civitai_credentials_test.dart` | 44 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/civitai_download_routes_test.dart` | 616 | fake HTTP | `).readAsStringSync(),` | fake HTTP stand-in server |
| `test/services/image/civitai_download_safety_test.dart` | 488 | fake HTTP | `test('a different file of the same name is left alone', () async {` | fake HTTP stand-in server |
| `test/services/image/civitai_download_transfer_test.dart` | 277 | fake HTTP | `test('a good file lands, and nothing is left staged', () async {` | fake HTTP stand-in server |
| `test/services/image/civitai_draw_things_test.dart` | 82 | fake HTTP | `await File(p.join(dir.path, 'custom_lora.json')).readAsString(),` | fake HTTP stand-in server |
| `test/services/image/civitai_folder_rules_test.dart` | 461 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/civitai_key_routes_test.dart` | 297 | fake HTTP | `test('a session alone cannot store a key', () async {` | fake HTTP stand-in server |
| `test/services/image/civitai_live_test.dart` | 74 | fake HTTP | `File('test/fixtures/civitai/version_$id.json').readAsStringSync(),` | fake HTTP stand-in server |
| `test/services/image/civitai_lora_tag_test.dart` | 141 | fake HTTP | `File(p.join(models.path, 'custom_lora.json')).readAsStringSync(),` | fake HTTP stand-in server |
| `test/services/image/civitai_model_detail_test.dart` | 35 | fake HTTP | `test('a LoRA row keeps its picture, count, and description', () {` | fake HTTP stand-in server |
| `test/services/image/civitai_phone_images_test.dart` | 160 | fake HTTP | `return jsonDecode(await response.readAsString()) as Map<String, dynamic>;` | fake HTTP stand-in server |
| `test/services/image/civitai_placement_test.dart` | 118 | fake HTTP | `).readAsStringSync(),` | fake HTTP stand-in server |
| `test/services/image/civitai_plan_test.dart` | 547 | fake HTTP | `).readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/civitai_red_key_test.dart` | 42 | fake HTTP | `test('adult search uses the same key on civitai.red', () async {` | fake HTTP stand-in server |
| `test/services/image/civitai_relay_test.dart` | 230 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/civitai_route_support.dart` | 87 | fake HTTP | `return jsonDecode(await response.readAsString()) as Map<String, dynamic>;` | fake HTTP stand-in server |
| `test/services/image/civitai_search_pages_test.dart` | 290 | fake HTTP | `test('sends every base as its own baseModels value', () {` | fake HTTP stand-in server |
| `test/services/image/civitai_search_paging_route_test.dart` | 156 | fake HTTP | `return jsonDecode(await response.readAsString()) as Map<String, dynamic>;` | fake HTTP stand-in server |
| `test/services/image/civitai_search_route_test.dart` | 121 | fake HTTP | `final body = jsonDecode(await response.readAsString()) as Map;` | fake HTTP stand-in server |
| `test/services/image/civitai_sweep_test.dart` | 206 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/civitai_test_server.dart` | 155 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/civitai_type_folders_route_test.dart` | 164 | fake HTTP | `).readAsStringSync(),` | fake HTTP stand-in server |
| `test/services/image/comfy_cancel_test.dart` | 336 | fake HTTP | `server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/comfy_catalog_test.dart` | 84 | fake HTTP | `test('unions checkpoints and diffusion_models without dupes', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_chained_edit_prompt_test.dart` | 95 | fake HTTP | `test('exposed edit prompt survives concatenate, switch, and preview', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_desktop_locator_test.dart` | 101 | fake HTTP | `test('finds a Comfy Desktop loader beside a relative main.py', () async {` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_existing_support_test.dart` | 88 | fake HTTP | `expect(await loader.readAsString(), '# custom loader');` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_gate_test.dart` | 646 | fake HTTP | `expect(loader.readAsStringSync(), kStockCity96Loader);` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_harden_test.dart` | 766 | fake HTTP | `expect(loader.readAsStringSync(), _patched);` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_loader_dirs_test.dart` | 98 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_normalized_support_test.dart` | 47 | fake HTTP | `test('acknowledgement and submit URL agree for $raw', () async {` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_patch_test.dart` | 32 | fake HTTP | `test('stock City96 loader source gains the Qwen-Image path', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_city96_portable_locator_test.dart` | 36 | fake HTTP | `expect(await loader.readAsString(), 'portable loader');` | fake HTTP stand-in server |
| `test/services/image/comfy_create_presets_test.dart` | 330 | fake HTTP | `test('ids are unique and cover SD + Flux + Qwen + ZIT', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_edit_post_test.dart` | 171 | fake HTTP | `comfy.server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/comfy_edit_preset_schema_test.dart` | 74 | fake HTTP | `final raw = File('test/fixtures/comfy_object_info_subset.json').readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/comfy_edit_workflow_test.dart` | 253 | fake HTTP | `test('an exact-match token becomes the TYPED value (int/double), not a string',` | fake HTTP stand-in server |
| `test/services/image/comfy_error_wording_test.dart` | 110 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/comfy_image_compare_output_test.dart` | 80 | fake HTTP | `test('UI graph omits an incomplete terminal comparison output', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_model_roots_stale_port_test.dart` | 67 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/comfy_node_list_retry_test.dart` | 162 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/comfy_one_path_test.dart` | 138 | fake HTTP | `).readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/comfy_posted_graph_test.dart` | 430 | fake HTTP | `expect(loader.readAsStringSync(), contains('arch == "qwen3vl"'));` | fake HTTP stand-in server |
| `test/services/image/comfy_reroute_convert_test.dart` | 94 | fake HTTP | `test('a link through one Reroute reaches the consumer', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_saved_gguf_edit_test.dart` | 66 | fake HTTP | `test('saved and built-in workflows with the same name stay distinct', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_shift_default_test.dart` | 306 | fake HTTP | `jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,` | fake HTTP stand-in server |
| `test/services/image/comfy_shift_posted_test.dart` | 184 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/comfy_subgraph_widget_values_test.dart` | 276 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/comfy_template_prompt_order_test.dart` | 77 | fake HTTP | `final raw = jsonDecode(file.readAsStringSync());` | fake HTTP stand-in server |
| `test/services/image/comfy_text_generate_widgets_test.dart` | 146 | fake HTTP | `).readAsStringSync(),` | fake HTTP stand-in server |
| `test/services/image/comfy_type_folders_test.dart` | 239 | fake HTTP | `test('each kind keeps its own folder', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_url_probe_test.dart` | 283 | fake HTTP | `final s = _Server._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));` | fake HTTP stand-in server |
| `test/services/image/comfy_watch_test.dart` | 201 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/comfy_workflow_adapt_test.dart` | 78 | fake HTTP | `test('adapt tokenizes prompt, seed, size, and model drawers', () {` | fake HTTP stand-in server |
| `test/services/image/comfy_workflow_convert_test.dart` | 156 | fake HTTP | `test('flat UI workflow becomes API nodes with named widgets + links', () {` | fake HTTP stand-in server |
| `test/services/image/dt_lora_catalog_write_test.dart` | 169 | fake HTTP | `List<dynamic> rows() => jsonDecode(catalog.readAsStringSync()) as List;` | fake HTTP stand-in server |
| `test/services/image/edit_profile_test.dart` | 67 | fake HTTP | `test('the values the model needs to produce an image at all', () {` | fake HTTP stand-in server |
| `test/services/image/expression_pack_flight_test.dart` | 230 | fake HTTP | `test('ComfyUI with a ready Edit graph: Edit', () async {` | fake HTTP stand-in server |
| `test/services/image/fake_win32.dart` | 204 | fake HTTP | `(no assertion line)` | fake HTTP stand-in server |
| `test/services/image/gguf_loader_suite_test.dart` | 318 | fake HTTP | `test('GGUF loaders and the LoRA splice keep the downloaded filenames', () {` | fake HTTP stand-in server |
| `test/services/image/gguf_review_regression_test.dart` | 215 | fake HTTP | `test('linked subgraph prompt still becomes the user prompt', () {` | fake HTTP stand-in server |
| `test/services/image/gguf_uploaded_prompt_test.dart` | 98 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/gguf_workflow_compat_test.dart` | 61 | fake HTTP | `test('GGUF UI workflow keeps loader widgets and exposes model slots', () {` | fake HTTP stand-in server |
| `test/services/image/image_job_pins_test.dart` | 294 | fake HTTP | `).readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/image_source_test.dart` | 64 | fake HTTP | `final code = f.readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/image_studio_remote_test.dart` | 239 | fake HTTP | `test('empty Studio URL falls back to chat URL without inventing a key', () {` | fake HTTP stand-in server |
| `test/services/image/image_submit_error_test.dart` | 72 | fake HTTP | `test('node 28 keeps its own detail, not another node’s summary', () {` | fake HTTP stand-in server |
| `test/services/image/image_surface_test.dart` | 168 | fake HTTP | `.readAsStringSync()` | fake HTTP stand-in server |
| `test/services/image/local_model_roots_test.dart` | 271 | fake HTTP | `test('Desktop yaml base path is the models folder', () {` | fake HTTP stand-in server |
| `test/services/image/lora_base_filter_test.dart` | 63 | fake HTTP | `test('Draw Things version ids map onto the checkpoint family', () {` | fake HTTP stand-in server |
| `test/services/image/lora_slots_test.dart` | 57 | fake HTTP | `test('legacy single LoRA loads into slot 0', () {` | fake HTTP stand-in server |
| `test/services/image/model_family_test.dart` | 80 | fake HTTP | `test('recognizes SDXL variants', () {` | fake HTTP stand-in server |
| `test/services/image/qwen_edit_full_denoise_test.dart` | 103 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/qwen_latent_edit_graph_menu_test.dart` | 142 | fake HTTP | `test('saved Qwen latent-source subgraph belongs in the Edit menu', () {` | fake HTTP stand-in server |
| `test/services/image/remote_checkpoint_guard_test.dart` | 128 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/remote_studio_panel_test.dart` | 214 | fake HTTP | `test('Nano lists the model\'s own sizes and picks the Studio size', () {` | fake HTTP stand-in server |
| `test/services/image/studio_desk_picks_test.dart` | 126 | fake HTTP | `jsonDecode(File(_klein).readAsStringSync()) as Map<String, dynamic>;` | fake HTTP stand-in server |
| `test/services/image/studio_desk_readiness_test.dart` | 399 | fake HTTP | `).readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/studio_graph_menu_listings_test.dart` | 36 | fake HTTP | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake HTTP stand-in server |
| `test/services/image/studio_graph_menu_load_test.dart` | 109 | fake HTTP | `String _fixture(String name) => File('$_fixtures/$name').readAsStringSync();` | fake HTTP stand-in server |
| `test/services/image/studio_graph_menu_test.dart` | 119 | fake HTTP | `testWidgets('the graph sheet shows the title and hides the stored id', (` | fake HTTP stand-in server |
| `test/services/image/studio_graph_model_filter_test.dart` | 84 | fake HTTP | `test('a loaded Z-Image file lists only the graph that can load it', () {` | fake HTTP stand-in server |
| `test/services/image/studio_installed_choice_test.dart` | 181 | fake HTTP | `test('a diffusion workflow does not take a checkpoint-only file', () {` | fake HTTP stand-in server |
| `test/services/image/studio_model_roots_test.dart` | 116 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/image/studio_ready_service_test.dart` | 494 | fake HTTP | `jsonDecode(File(_kleinFile).readAsStringSync()) as Map<String, dynamic>;` | fake HTTP stand-in server |
| `test/services/image/studio_ready_words_test.dart` | 279 | fake HTTP | `test('names the empty slots of a template graph', () {` | fake HTTP stand-in server |
| `test/services/image/studio_recent_store_test.dart` | 202 | fake HTTP | `final kept = jsonDecode(notes.readAsStringSync()) as Map<String, dynamic>;` | fake HTTP stand-in server |
| `test/services/image/studio_workflow_resolve_test.dart` | 518 | fake HTTP | `test('a gguf file is not submitted through UNETLoader', () {` | fake HTTP stand-in server |
| `test/services/image/support_autofill_test.dart` | 92 | fake HTTP | `test('a Z-Image model gets the Qwen encoder and the ae VAE', () {` | fake HTTP stand-in server |
| `test/services/image/support_fit_test.dart` | 132 | fake HTTP | `test('takes the Qwen3-VL 8B encoder and both prompt enhancers', () {` | fake HTTP stand-in server |
| `test/services/kobold/chat_restart_keeps_vision_test.dart` | 85 | fake engine | `test('a restart that puts chat back on a preset\'s own model keeps its '` | fake engine receipt |
| `test/services/kobold/engine_check_race_test.dart` | 55 | fake engine | `test('a check that loses its engine mid-way does not crash the one '` | fake engine receipt |
| `test/services/kobold/kcpps_codec_test.dart` | 182 | fake engine | `final text = File(_fixture).readAsStringSync();` | fake engine receipt |
| `test/services/kobold/kcpps_draft_settings_test.dart` | 85 | fake engine | `test('tokens guessed each step and the draft heads are read and written '` | fake engine receipt |
| `test/services/kobold/kcpps_editor_keys_test.dart` | 111 | fake engine | `test('experts for the first N layers are kept as N', () {` | fake engine receipt |
| `test/services/kobold/kcpps_launch_map_test.dart` | 167 | fake engine | `original = (readKcpps(File(_fixture).readAsStringSync()) as KcppsOk).raw;` | fake engine receipt |
| `test/services/kobold/kcpps_library_test.dart` | 132 | fake engine | `final line = kcppsShortLine(readKcpps(export.readAsStringSync()));` | fake engine receipt |
| `test/services/kobold/kcpps_mmq_word_test.dart` | 54 | fake engine | `test('MMQ is off when the CUDA list says nommq, as KoboldCpp reads it, '` | fake engine receipt |
| `test/services/kobold/kcpps_model_path_test.dart` | 207 | fake engine | `test('the model a config names is found the way KoboldCpp finds it', () {` | fake engine receipt |
| `test/services/kobold/kcpps_old_names_test.dart` | 625 | fake engine | `final text = File(_fixture).readAsStringSync();` | fake engine receipt |
| `test/services/kobold/kcpps_reader_agrees_with_launch_test.dart` | 47 | fake engine | `test('sliding window is shown when the launch leaves it on with fast '` | fake engine receipt |
| `test/services/kobold/kcpps_reader_never_throws_test.dart` | 118 | fake engine | `test('whatever a setting holds, the file reads, and what was read can be '` | fake engine receipt |
| `test/services/kobold/kcpps_risky_hordeconfig_test.dart` | 103 | fake engine | `).readAsStringSync();` | fake engine receipt |
| `test/services/kobold/kcpps_risky_preset_test.dart` | 237 | fake engine | `final text = File(_fixture).readAsStringSync();` | fake engine receipt |
| `test/services/kobold/kcpps_two_knob_batch_test.dart` | 195 | fake engine | `(jsonDecode(File(path).readAsStringSync()) as Map).cast<String, dynamic>();` | fake engine receipt |
| `test/services/kobold/kobold_admin_unload_off_test.dart` | 157 | fake engine | `config: (jsonDecode(staged.readAsStringSync()) as Map)` | fake engine receipt |
| `test/services/kobold/kobold_app_config_test.dart` | 153 | fake engine | `test('by default KoboldCpp fits the model: automatic layers, no lock, '` | fake engine receipt |
| `test/services/kobold/kobold_auto_keeper_test.dart` | 280 | fake engine | `jsonDecode(File('$_fixtures/$fixture.json').readAsStringSync()) as Map;` | fake engine receipt |
| `test/services/kobold/kobold_auto_launch_test.dart` | 124 | fake engine | `final side = jsonDecode(File('$fx/$fixture.json').readAsStringSync()) as Map;` | fake engine receipt |
| `test/services/kobold/kobold_auto_tuning_test.dart` | 236 | fake engine | `final side = (jsonDecode(File('$_dir/$name.json').readAsStringSync()) as Map)` | fake engine receipt |
| `test/services/kobold/kobold_awaited_hardware_test.dart` | 94 | fake engine | `final side = jsonDecode(File('$fx/$fixture.json').readAsStringSync()) as Map;` | fake engine receipt |
| `test/services/kobold/kobold_backend_choice_test.dart` | 285 | fake engine | `test('with none chosen, the detected card decides', () {` | fake engine receipt |
| `test/services/kobold/kobold_batch_migration_test.dart` | 39 | fake engine | `test('a fresh install is on Auto', () async {` | fake engine receipt |
| `test/services/kobold/kobold_card_split_test.dart` | 195 | fake engine | `kobold: FakeKoboldService(),` | fake engine receipt |
| `test/services/kobold/kobold_chat_template_test.dart` | 238 | fake engine | `expect(await File(template).readAsString(), content);` | fake engine receipt |
| `test/services/kobold/kobold_choose_preset_test.dart` | 74 | fake engine | `test('a preset that names a model on this disk is kept for that model, '` | fake engine receipt |
| `test/services/kobold/kobold_context_ceiling_test.dart` | 63 | fake engine | `test(` | fake engine receipt |
| `test/services/kobold/kobold_first_reply_rule_test.dart` | 57 | fake engine | `test('a finished reply is KoboldCpp\'s CtxLimit line, and nothing before '` | fake engine receipt |
| `test/services/kobold/kobold_flash_attention_rule_test.dart` | 153 | fake engine | `test('Gemma 4 on Vulkan: flash attention off, and the cache full size '` | fake engine receipt |
| `test/services/kobold/kobold_flash_cache_pair_test.dart` | 123 | fake engine | `test('a compressed cache turns flash attention on; a full one keeps the '` | fake engine receipt |
| `test/services/kobold/kobold_generated_preset_test.dart` | 44 | fake engine | `test('the preset forces the fit and carries the padding the estimate '` | fake engine receipt |
| `test/services/kobold/kobold_idle_unload_test.dart` | 686 | fake engine | `testWidgets('every status, and the phone, says Unloaded while the model is '` | fake engine receipt |
| `test/services/kobold/kobold_keep_recent_rule_test.dart` | 109 | fake engine | `(jsonDecode(File('$_fixtures/$name.json').readAsStringSync()) as Map)` | fake engine receipt |
| `test/services/kobold/kobold_keeper_idle_test.dart` | 64 | fake engine | `test('a slow save keeps the engine busy: the idle time counts from the end '` | fake engine receipt |
| `test/services/kobold/kobold_keeper_plan_test.dart` | 139 | fake engine | `test("an ordinary model on the app's own engine is kept", () {` | fake engine receipt |
| `test/services/kobold/kobold_kept_engine_tool_test_test.dart` | 145 | fake engine | `test('after a refused reload that keeps the old model, the pill names that '` | fake engine receipt |
| `test/services/kobold/kobold_launch_failure_test.dart` | 116 | fake engine | `test('the ROCm build running out of memory on the first prompt', () {` | fake engine receipt |
| `test/services/kobold/kobold_launch_resolver_test.dart` | 210 | fake engine | `class _Kobold extends FakeKoboldService {` | fake engine receipt |
| `test/services/kobold/kobold_listen_address_test.dart` | 125 | fake engine | `config: (jsonDecode(staged.readAsStringSync()) as Map)` | fake engine receipt |
| `test/services/kobold/kobold_measured_preset_test.dart` | 165 | fake engine | `test("the speed test's preset for the model, measured here", () async {` | fake engine receipt |
| `test/services/kobold/kobold_min_version_test.dart` | 53 | fake engine | `test('an engine before 1.112 is too old', () {` | fake engine receipt |
| `test/services/kobold/kobold_mmq_learning_test.dart` | 76 | fake engine | `test('a real KoboldCpp speed line is read; other lines are not', () {` | fake engine receipt |
| `test/services/kobold/kobold_mmq_trial_test.dart` | 180 | fake engine | `test('three replies too short to time do not end the "on" trial', () {` | fake engine receipt |
| `test/services/kobold/kobold_model_in_use_test.dart` | 121 | fake engine | `kobold: FakeKoboldService(),` | fake engine receipt |
| `test/services/kobold/kobold_notify_after_dispose_test.dart` | 42 | fake engine | `test('a log line that lands after dispose tells no one and throws '` | fake engine receipt |
| `test/services/kobold/kobold_old_names_swaps_test.dart` | 136 | fake engine | `test('chat\'s preset changed to an old-style one is not loaded into the '` | fake engine receipt |
| `test/services/kobold/kobold_own_context_comes_back_test.dart` | 141 | fake engine | `test('a preset sets the context while it is chosen, and the user\'s own '` | fake engine receipt |
| `test/services/kobold/kobold_own_context_upgrade_test.dart` | 156 | fake engine | `test('clearing a small preset leaves 16,384, not its 8,192', () async {` | fake engine receipt |
| `test/services/kobold/kobold_preset_link_repair_test.dart` | 120 | fake engine | `test('a link to a preset that loads another model on this computer is '` | fake engine receipt |
| `test/services/kobold/kobold_preset_links_at_start_test.dart` | 53 | fake engine | `test('the app removes a wrong link when it starts, and keeps a right '` | fake engine receipt |
| `test/services/kobold/kobold_reload_check_test.dart` | 273 | fake engine | `jsonDecode(File(p.join(adminDir, name)).readAsStringSync()) as Map;` | fake engine receipt |
| `test/services/kobold/kobold_reload_keeps_engine_test.dart` | 263 | fake engine | `admin404 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake engine receipt |
| `test/services/kobold/kobold_reload_puts_choice_back_test.dart` | 222 | fake engine | `).readAsStringSync(),` | fake engine receipt |
| `test/services/kobold/kobold_request_queue_test.dart` | 94 | fake engine | `test('requests run one at a time, in the order they came', () async {` | fake engine receipt |
| `test/services/kobold/kobold_requests_wait_test.dart` | 171 | fake engine | `List<String> _marks(FakeKoboldEngine engine, List<String> marks) => [` | fake engine receipt |
| `test/services/kobold/kobold_resident_generation_test.dart` | 58 | fake engine | `test('goes up when a load is read back as what was asked for, and only '` | fake engine receipt |
| `test/services/kobold/kobold_risky_preset_swaps_test.dart` | 112 | fake engine | `test('chat\'s preset changed to a risky one is not loaded into the running '` | fake engine receipt |
| `test/services/kobold/kobold_slot_api_test.dart` | 105 | fake engine | `late FakeKoboldEngine engine;` | fake engine receipt |
| `test/services/kobold/kobold_slot_keeper_engine_test.dart` | 412 | fake engine | `late FakeKoboldEngine engine;` | fake engine receipt |
| `test/services/kobold/kobold_slot_keeper_forget_test.dart` | 121 | fake engine | `test('a chat deleted while its save is running is not kept when the save '` | fake engine receipt |
| `test/services/kobold/kobold_slot_keeper_slow_save_test.dart` | 53 | fake engine | `test('a save that does not answer in time lets every chat go for the load, '` | fake engine receipt |
| `test/services/kobold/kobold_slot_keeper_test.dart` | 376 | fake engine | `test(` | fake engine receipt |
| `test/services/kobold/kobold_speed_lines_test.dart` | 89 | fake engine | `test('a line ended only by the next print counts once, as soon as it '` | fake engine receipt |
| `test/services/kobold/kobold_speed_plan_test.dart` | 229 | fake engine | `test('batch, then MMQ, then mmap, then flash attention on an NVIDIA '` | fake engine receipt |
| `test/services/kobold/kobold_speed_test_hold_test.dart` | 259 | fake engine | `late Map<FakeEngineRequest, String> servedBy;` | fake engine receipt |
| `test/services/kobold/kobold_speed_test_run_test.dart` | 291 | fake engine | `(jsonDecode(File(path).readAsStringSync()) as Map).cast<String, dynamic>();` | fake engine receipt |
| `test/services/kobold/kobold_stage_context_test.dart` | 67 | fake engine | `test('a chat preset that names a context holds prompts to it at once, '` | fake engine receipt |
| `test/services/kobold/kobold_stage_header_cache_test.dart` | 86 | fake engine | `(jsonDecode(File('$fx.json').readAsStringSync())` | fake engine receipt |
| `test/services/kobold/kobold_start_batch_test.dart` | 170 | fake engine | `final side = (jsonDecode(File('$_dir/$name.json').readAsStringSync()) as Map)` | fake engine receipt |
| `test/services/kobold/kobold_start_recovers_test.dart` | 199 | fake engine | `test(` | fake engine receipt |
| `test/services/kobold/kobold_start_slot_test.dart` | 70 | fake engine | `test('a start that cannot stop the engine it replaces throws that, and '` | fake engine receipt |
| `test/services/kobold/kobold_status_facts_backend_test.dart` | 260 | fake engine | `final side = (jsonDecode(File('$_dir/$name.json').readAsStringSync()) as Map)` | fake engine receipt |
| `test/services/kobold/kobold_status_facts_manual_layers_test.dart` | 132 | fake engine | `(jsonDecode(File('$fx.json').readAsStringSync())` | fake engine receipt |
| `test/services/kobold/kobold_stop_reason_status_test.dart` | 107 | fake engine | `test('an engine that stops on its own leaves why on the status line, '` | fake engine receipt |
| `test/services/kobold/kobold_stop_reason_sticks_test.dart` | 134 | fake engine | `stranger = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake engine receipt |
| `test/services/kobold/kobold_stop_while_starting_test.dart` | 150 | fake engine | `test('Stop pressed while the free memory is being read: nothing is spawned, '` | fake engine receipt |
| `test/services/kobold/kobold_swap_late_answer_test.dart` | 46 | fake engine | `test('a helper model swapped in and chat put back, each answer read after '` | fake engine receipt |
| `test/services/kobold/kobold_swap_wait_test.dart` | 90 | fake engine | `test('the old model answering after the request is not the new one', () {` | fake engine receipt |
| `test/services/kobold/kobold_thinking_key_test.dart` | 91 | fake engine | `server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake engine receipt |
| `test/services/kobold/kobold_threads_rule_test.dart` | 165 | fake engine | `test(` | fake engine receipt |
| `test/services/kobold/kobold_tool_crash_routing_test.dart` | 85 | fake engine | `test(` | fake engine receipt |
| `test/services/kobold/kobold_update_gate_startup_test.dart` | 43 | fake engine | `test('the gate waits for the storage root, so an old engine is seen on '` | fake engine receipt |
| `test/services/kobold/kobold_update_gate_test.dart` | 89 | fake engine | `test('not installed shows nothing, even below the floor', () {` | fake engine receipt |
| `test/services/kobold/kobold_wire_test.dart` | 128 | fake engine | `server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake engine receipt |
| `test/services/kobold/lane_chat_host_test.dart` | 85 | fake engine | `test('a chat that moved onto KoboldCpp since the job was first asked for '` | fake engine receipt |
| `test/services/kobold/loopback_kobold.dart` | 185 | fake engine | `jsonDecode(File(p.join(adminDir, name)).readAsStringSync()) as Map;` | fake engine receipt |
| `test/services/kobold/old_engine_refused_test.dart` | 71 | fake engine | `test('an engine older than 1.112 is not started, and the reason says to '` | fake engine receipt |
| `test/services/kobold/phone_stop_cancels_preparing_start_test.dart` | 126 | fake engine | `test('the phone\'s Stop while a start is being prepared: nothing is '` | fake engine receipt |
| `test/services/kobold/prompt_context_test.dart` | 42 | fake engine | `test('a chat asking for more than the engine holds gets what it holds', () {` | fake engine receipt |
| `test/services/kobold/refused_start_connection_hint_test.dart` | 192 | fake engine | `test('the answer of an app start that is refused is the refusal', () async {` | fake engine receipt |
| `test/services/kobold/rocm_engine_version_test.dart` | 150 | fake engine | `server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake engine receipt |
| `test/services/kobold/rocm_first_reply_only_test.dart` | 161 | fake engine | `test('a crash on the first reply marks the machine, switches flash '` | fake engine receipt |
| `test/services/kobold/rocm_flash_attention_fallback_test.dart` | 89 | fake engine | `test('KoboldCpp runs flash attention unless a config turns it off', () {` | fake engine receipt |
| `test/services/kobold/speed_test_rig.dart` | 221 | fake engine | `(jsonDecode(File(p.join(adminDir, name)).readAsStringSync()) as Map)` | fake engine receipt |
| `test/services/kobold/stale_engine_version_test.dart` | 120 | fake engine | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | fake engine receipt |
| `test/services/kobold/swap_restart_test.dart` | 221 | fake engine | `test('is restarted without being asked to reload first', () async {` | fake engine receipt |
| `test/services/kobold/trial_purpose_test.dart` | 36 | fake engine | `test('a trial is loaded "for the speed test", not "for the story"', () async {` | fake engine receipt |
| `test/services/opencode/opencode_client_test.dart` | 227 | fake HTTP | `test('SSE parser yields text delta then idle', () {` | fake HTTP stand-in server |
| `test/services/opencode/opencode_config_test.dart` | 167 | fake HTTP | `test('OpenCode agent prompt is the card plus write-not-joke', () {` | fake HTTP stand-in server |
| `test/services/opencode/opencode_keep_session_test.dart` | 60 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/opencode/opencode_manager_test.dart` | 283 | fake HTTP | `expect(File(mgr.closet.binaryPath).readAsStringSync(), 'FAKE-OPENCODE');` | fake HTTP stand-in server |
| `test/services/opencode/opencode_part_routing_test.dart` | 39 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/opencode/opencode_pin_test.dart` | 105 | fake HTTP | `test('latest download URL is GitHub latest, not brew', () {` | fake HTTP stand-in server |
| `test/services/opencode/opencode_pinned_install_test.dart` | 69 | fake HTTP | `test('a fresh install asks for the pinned release asset', () async {` | fake HTTP stand-in server |
| `test/services/opencode/opencode_probe_installed_test.dart` | 31 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/opencode/opencode_pump_reliability_test.dart` | 145 | fake HTTP | `test(` | fake HTTP stand-in server |
| `test/services/opencode/opencode_turn_end_test.dart` | 167 | fake HTTP | `test('MessageAbortedError is parsed, not Map.toString, and not spoken', () {` | fake HTTP stand-in server |
| `test/services/story/chat_distiller_memory_test.dart` | 331 | E2E pin | `test('journal cards and growth rings reach the distiller where they '` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/chat_sources_test.dart` | 220 | E2E pin | `test('lists chats the user wrote in, newest first, with counts', () async {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/chat_to_story_persist_test.dart` | 45 | E2E pin | `test('saveProject inserts a fresh chat-to-story project and assigns dbId',` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/faithful_mode_test.dart` | 227 | E2E pin | `test('faithful novella is scoped to the one session and configured', () {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_json_think_test.dart` | 55 | E2E pin | `test('drops an unterminated think block in prose output', () {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_lane_swap_test.dart` | 203 | E2E pin | `test('three calls on one local job hold its model three times and put '` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_narration_script_test.dart` | 42 | E2E pin | `test('script lines are voiced by speaker label', () {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_run_summary_test.dart` | 48 | E2E pin | `test('time is totalled per job, in planning, prose, review order', () {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_shelf_test.dart` | 80 | E2E pin | `test('a draft left on a later step says so, even with the idea written', () {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_tools_test.dart` | 275 | E2E pin | `test('a review verdict', () {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_world_pipeline_test.dart` | 350 | E2E pin | `File('assets/worlds/starter/greenhollow.fpworld').readAsStringSync(),` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/story_world_test.dart` | 425 | E2E pin | `File('assets/worlds/starter/greenhollow.fpworld').readAsStringSync(),` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/studio_leaves_test.dart` | 348 | E2E pin | `test('reads tags through fences, prose and an unclosed think block', () {` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/story/studio_pipeline_test.dart` | 480 | E2E pin | `test('Studio bible: world, interviews, and an arc the reviewer bounces '` | integration_test/story_autowrite_test.dart + story_pipeline_test.dart |
| `test/services/waifu/waifu_backend_reseat_test.dart` | 55 | scripted LLM | `final raw = await File(closet.configFilePath).readAsString();` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_context_meter_test.dart` | 51 | scripted LLM | `test('idle estimate includes OpenCode tools and MCP schemas', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_coworker_prompt_test.dart` | 125 | scripted LLM | `test('persona sits on top of the coding preamble', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_emphasis_test.dart` | 28 | scripted LLM | `test('closed ** pairs become bold runs without leftover markers', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_folder_hidden_test.dart` | 28 | scripted LLM | `test('visible() hides dot folders until includeHidden', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_folder_listing_test.dart` | 49 | scripted LLM | `test('lists child directories and project markers in this folder', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_fresh_persona_test.dart` | 86 | scripted LLM | `test('a card edit makes the next turn reseat', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_honest_controls_test.dart` | 237 | scripted LLM | `jsonDecode(await File(manager.closet.configFilePath).readAsString())` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_msg_kind_test.dart` | 45 | scripted LLM | `test('recap kind is recap; a typed compact prefix stays a user line', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_opencode_preamble_turn_test.dart` | 38 | scripted LLM | `test(` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_opencode_undo_test.dart` | 46 | scripted LLM | `test('undo posts OpenCode revert for the last assistant message', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_path_mode_store_test.dart` | 30 | scripted LLM | `test('whole-disk choice survives a parked-session reload', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_path_modes_test.dart` | 21 | scripted LLM | `test('honesty, Yolo, MCP, and tool copy tell the selected truth', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_porch_policy_test.dart` | 22 | scripted LLM | `test('Build, Plan and the wrap-up voice all carry the porch policy', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_resume_opencode_session_test.dart` | 60 | scripted LLM | `test('the OpenCode session id survives save and load', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_send_sync_prefix_test.dart` | 23 | scripted LLM | `test('send records the user line before any await', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_sit_down_test.dart` | 94 | scripted LLM | `test(` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_skills_test.dart` | 75 | scripted LLM | `test('sandbox and ensureSkillsDir create library/skills', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_speech_test.dart` | 52 | scripted LLM | `test('native think then unquoted wrap-up is still spoken, not Thought', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_stage_test.dart` | 86 | scripted LLM | `test('Stop, undo and redo are stage rows that use her name', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_status_test.dart` | 71 | scripted LLM | `testWidgets('the status line paints while a turn runs', (tester) async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_store_projects_test.dart` | 151 | scripted LLM | `expect(await kept.readAsString(), contains('/old/project'));` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_tokens_used_persist_test.dart` | 65 | scripted LLM | `test('resume restores tokensUsed so the context bar is not 0/N', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_tools_mcp_test.dart` | 216 | scripted LLM | `test('opt-in with loaded cards writes a remote loopback mcp map', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_turn_receipt_test.dart` | 30 | scripted LLM | `test('one file names her and the path', () {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_turn_rows_and_undo_test.dart` | 110 | scripted LLM | `test('pending, running, completed for one call is one saved row', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_voice_pass_test.dart` | 75 | scripted LLM | `test('a turn with no wrap-up ends on a quiet-finish stage line', () async {` | ScriptedWaifuLlm receipt |
| `test/services/waifu/waifu_voice_speech_route_test.dart` | 51 | scripted LLM | `test('coding pass text is Thought; voice pass text is the spoken bubble', () {` | ScriptedWaifuLlm receipt |
| `test/services/web/auth_service_test.dart` | 551 | E2E pin | `test('first run requires setup, then does not', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/auth_setup_csrf_test.dart` | 113 | E2E pin | `test('a cross-site POST from the host browser cannot claim the account',` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/backend_preview_step_up_test.dart` | 246 | E2E pin | `jsonDecode(await res.readAsString())['error'],` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/backup_routes_step_up_test.dart` | 161 | E2E pin | `final list = jsonDecode(await made.readAsString())['snapshots'] as List;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/card_look_wire_test.dart` | 59 | E2E pin | `test('1:1: every bubble carries the card font and colours', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/cast_queue_route_test.dart` | 133 | E2E pin | `final payload = jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_authoring_facade_test.dart` | 128 | E2E pin | `test('addLook → looks/ (isLook); addAvatar → an expression (label, !isLook)',` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_authoring_test.dart` | 172 | E2E pin | `test('avatar add / list / prime / remove round-trip', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_avatar_routes_test.dart` | 155 | E2E pin | `final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_create_test.dart` | 327 | E2E pin | `test('creates a character with lorebook + realism seeds and a PNG', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_facade_avatar_memo_test.dart` | 82 | E2E pin | `test('the avatar version is memoized, and invalidation refreshes it',` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_facade_byaf_import_test.dart` | 305 | E2E pin | `test('imports every extra image as a gallery look', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_facade_test.dart` | 76 | E2E pin | `test('list returns characters sorted by name with parsed tags', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_library_bulk_move_test.dart` | 113 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_stats_facade_test.dart` | 57 | E2E pin | `test('stats match the desktop counts', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/character_voice_override_test.dart` | 91 | E2E pin | `test('a character with no voice follows the global one (null, not empty)',` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chargen_creator_realism_test.dart` | 57 | E2E pin | `test('a created card starts Realism where Porch Life has it', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chargen_facade_test.dart` | 65 | E2E pin | `test('persists a generated card and assigns an id + image path', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chargen_greeting_recipe_restart_test.dart` | 266 | E2E pin | `test('a rewrite after a restart keeps the tone, length and lore', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chargen_greeting_routes_test.dart` | 1324 | E2E pin | `final text = await res.readAsString();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chargen_outfit_routes_test.dart` | 166 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chargen_portrait_seed_test.dart` | 74 | E2E pin | `test('the LLM prompt wins, with the character name stripped', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_facade_needs_enabled_test.dart` | 70 | E2E pin | `test('E1 1:1 with Hygiene+Fun off: chips carry enabledNeeds (5, canonical) '` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_fork_test.dart` | 82 | E2E pin | `expect(jsonDecode(await res.readAsString()), {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_insert_image_test.dart` | 154 | E2E pin | `test('resolves the filename and attaches an image message', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_package_facade_test.dart` | 293 | E2E pin | `expect(await res.readAsString(), contains('hello there'));` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_regenerate_main_character_test.dart` | 201 | E2E pin | `test('the snapshot carries the buried host index, and null when the host '` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_send_image_test.dart` | 17 | E2E pin | `test('decodes raw and data-URL base64', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_session_facade_test.dart` | 77 | E2E pin | `test('list(groupId) returns that group without activating a chat', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_tools_facade_test.dart` | 306 | E2E pin | `test('state() mirrors the desktop sidebar sections', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/chat_tools_summary_journal_gate_test.dart` | 192 | E2E pin | `final body = jsonDecode(await res.readAsString()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/city96_no_ask_test.dart` | 245 | E2E pin | `expect(loader.readAsStringSync(), kStockCity96Loader);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/client_ip_proxy_xff_test.dart` | 57 | E2E pin | `test('loopback proxy uses the appended hop, not a client leftmost spoof', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/client_ip_real_ip_test.dart` | 83 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/client_ip_test.dart` | 59 | E2E pin | `test('a LAN peer cannot substitute X-Forwarded-For for its real address', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/clock_only_reply_phone_chips_test.dart` | 151 | E2E pin | `FakeBackendServer? backend;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/cors_origin_test.dart` | 62 | E2E pin | `test('allows Vite 5173 / 5174 / preview 4173 on loopback', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/desk_graphs.dart` | 84 | E2E pin | `(no assertion line)` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/engine_recheck_phone_test.dart` | 93 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/expression_intensity_routes_test.dart` | 68 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/expression_pack_routes_test.dart` | 528 | E2E pin | `test('nothing is running until one is started', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/expression_prompt_rules_routes_journey_test.dart` | 253 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/expression_workspace_routes_journey_test.dart` | 123 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/folders_preview_test.dart` | 112 | E2E pin | `test('a folder previews its members with the grid identity fields', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/gen_preset_routes_test.dart` | 225 | E2E pin | `jsonDecode(await res.readAsString()) as Map<String, dynamic>,` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/group_cast_relay_test.dart` | 82 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/group_dynamics_snapshot_test.dart` | 139 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/group_settings_test.dart` | 1520 | E2E pin | `test('updates settings-only fields and persists', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/growth_action_parity_test.dart` | 31 | E2E pin | `).readAsStringSync();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/gzip_middleware_test.dart` | 73 | E2E pin | `expect(await res.readAsString(), bigJson);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/gzip_ndjson_test.dart` | 31 | E2E pin | `test('compresses application/x-ndjson (chat JSONL export)', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/host_turn_route_test.dart` | 69 | E2E pin | `final body = jsonDecode(await res.readAsString());` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_config_port_test.dart` | 46 | E2E pin | `test('a new port needs it, the same port does not', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_config_step_up_test.dart` | 33 | E2E pin | `test('unchanged hosts do not need step-up', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_desk_catalog_test.dart` | 379 | E2E pin | `'porch_create.json': File(_createFile).readAsStringSync(),` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_desk_edit_test.dart` | 139 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_desk_graph_test.dart` | 230 | E2E pin | `createGraph = File(_createFile).readAsStringSync();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_desk_harness.dart` | 270 | E2E pin | `final text = await res.readAsString();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_desk_routes_test.dart` | 189 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_desk_write_prompt_test.dart` | 125 | E2E pin | `jsonDecode(await res.readAsString()) as Map<String, dynamic>,` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_facade_city96_test.dart` | 90 | E2E pin | `expect(loader.readAsStringSync(), kStockCity96Loader);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_facade_generation_guard_test.dart` | 120 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_facade_test.dart` | 174 | E2E pin | `test('config reflects updates; api key write-only', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_installed_choice_cache_test.dart` | 78 | E2E pin | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_loader_support_routes_test.dart` | 66 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_ready_comfy_find_test.dart` | 73 | E2E pin | `final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_ready_comfy_shared_test.dart` | 53 | E2E pin | `final live = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_studio_remote_facade_test.dart` | 65 | E2E pin | `test('remoteApiUrl on image config does not rewrite chat\'s mouth', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/image_thumbnails_test.dart` | 87 | E2E pin | `test('opaque source is downscaled to a JPEG at the requested width', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/impersonate_hub_test.dart` | 69 | E2E pin | `test('a burst of snapshots is one replace-frame, then done', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/intel_mac_phone_status_test.dart` | 102 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/intel_mac_settings_save_test.dart` | 210 | E2E pin | `final read = jsonDecode(await got.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/inventory_bridge_test.dart` | 140 | E2E pin | `test('a payload that never mentions inventory keeps the base', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/journal_web_surface_test.dart` | 128 | E2E pin | `test('edit/pin/retire of the focused owner card works', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/kit_bridge_test.dart` | 170 | E2E pin | `test('the every-day payload: key absent', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_context_lock_test.dart` | 110 | E2E pin | `test('the rule: KoboldCpp is the backend and a preset is chosen', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_model_facade_test.dart` | 186 | E2E pin | `final side = jsonDecode(File('$fx.json').readAsStringSync()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_model_manual_layers_test.dart` | 83 | E2E pin | `final side = jsonDecode(File('$fx.json').readAsStringSync()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_model_measured_test.dart` | 105 | E2E pin | `final side = jsonDecode(File('$fx.json').readAsStringSync()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_model_outside_preset_test.dart` | 72 | E2E pin | `KoboldService get koboldService => FakeKoboldService();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_model_short_model_test.dart` | 98 | E2E pin | `final side = jsonDecode(File('$fx.json').readAsStringSync()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_model_swa_test.dart` | 132 | E2E pin | `jsonDecode(File('$headers/$fixture.json').readAsStringSync()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_model_unreadable_test.dart` | 85 | E2E pin | `final side = jsonDecode(File('$fx.json').readAsStringSync()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/local_models_rescan_test.dart` | 36 | E2E pin | `test('a model copied into the folder after startup is listed', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/lorebook_hand_edit_test.dart` | 39 | E2E pin | `test('a web entry edit reads as hand-edited, so a rewrite keeps it', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/lorebook_json_test.dart` | 87 | E2E pin | `test('advanced fields survive a web edit round-trip', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/member_switches_facade_test.dart` | 311 | E2E pin | `final out = jsonDecode(await res.readAsString());` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/needs_bars_feed_gate_test.dart` | 207 | E2E pin | `testWidgets("this chat's Afterglow off hides Lust and recovery on the "` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/needs_bars_group_gate_test.dart` | 763 | E2E pin | `testWidgets('a group member: bars follow all three switches', (tester) async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/needs_silent_card_phone_edit_test.dart` | 131 | E2E pin | `test('global $needsGlobal: the phone shows it and a save keeps the card '` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/needs_silent_card_web_test.dart` | 52 | E2E pin | `test('a partial save keeps a silent card silent', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/no_web_folder_grant_test.dart` | 48 | E2E pin | `final text = entity.readAsStringSync();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/objective_check_relay_test.dart` | 190 | E2E pin | `final backend = await FakeBackendServer.start(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/objectives_off_facade_test.dart` | 42 | E2E pin | `test('objectives block reports enabled from objectivesActive', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/old_names_preset_phone_test.dart` | 144 | E2E pin | `jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/own_context_comes_back_phone_test.dart` | 110 | E2E pin | `test('back to automatic puts back the user\'s own context', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/pack_import_discard_test.dart` | 81 | E2E pin | `test('discard refuses a concurrent real pack import', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/password_hasher_cost_test.dart` | 22 | E2E pin | `test('the web login the app builds hashes at the full Argon2 cost', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/password_hasher_test.dart` | 27 | E2E pin | `test('produces a PHC-format argon2id hash', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/persona_convert_routes_test.dart` | 62 | E2E pin | `test('the phone wizards can show the persona picture a new character '` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/persona_crud_test.dart` | 62 | E2E pin | `test('create, edit, list, delete', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/persona_files_test.dart` | 203 | E2E pin | `jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/phone_lora_facts_test.dart` | 28 | E2E pin | `test('phone LoRA facts keep a metadata mismatch', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/phone_names_the_running_model_test.dart` | 138 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/placeholder_portrait_relay_test.dart` | 147 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/pockets_director_phone_chips_test.dart` | 126 | E2E pin | `test('receipts alone reach the phone, trimmed, with no realism chips', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/porch_routes_test.dart` | 134 | E2E pin | `final report = jsonDecode(await first.readAsString()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/rate_limiter_bounded_test.dart` | 61 | E2E pin | `test('a flood of fresh usernames + spoofed IPs cannot grow the maps', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/rate_limiter_empty_ip_test.dart` | 25 | E2E pin | `test('empty IP is not unlimited — the sliding-window cap still applies', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/rate_limiter_test.dart` | 58 | E2E pin | `test('locks out after 5 consecutive failures', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/refused_start_phone_test.dart` | 158 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/reload_refusal_phone_test.dart` | 136 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/reply_context_route_test.dart` | 54 | E2E pin | `return (res.statusCode, jsonDecode(await res.readAsString()));` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/reprocess_feelings_route_test.dart` | 77 | E2E pin | `return (res.statusCode, jsonDecode(await res.readAsString()));` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/reprocess_needs_route_test.dart` | 54 | E2E pin | `expect(jsonDecode(await res.readAsString()), {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/restart_checks_first_test.dart` | 100 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/risky_preset_pick_test.dart` | 95 | E2E pin | `final error = jsonDecode(await res.readAsString())['error'] as String;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/routes/user_audio_routes_test.dart` | 172 | E2E pin | `final body = await res.readAsString();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/saved_prompt_routes_test.dart` | 130 | E2E pin | `jsonDecode(await res.readAsString()) as Map<String, dynamic>,` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/security_headers_test.dart` | 70 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/session_store_test.dart` | 54 | E2E pin | `test('create returns a raw token that validates to the user id', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/set_chat_preset_reload_test.dart` | 82 | E2E pin | `class _Kobold extends FakeKoboldService {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_appearance_wire_test.dart` | 137 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_appearance_write_test.dart` | 125 | E2E pin | `test('theme, font and corners follow only keys this build knows', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_bubble_opacity_test.dart` | 95 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_context_floor_test.dart` | 73 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_context_lock_test.dart` | 143 | E2E pin | `(jsonDecode(await res.readAsString()) as Map)['error'],` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_display_output_test.dart` | 42 | E2E pin | `test('read/update round-trips Display Output settings', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_idle_unload_test.dart` | 87 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_keep_recent_test.dart` | 91 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_relay_appearance_test.dart` | 49 | E2E pin | `test('settings_changed carries the appearance picks', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_sampling_test.dart` | 81 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_snapshot_appearance_test.dart` | 52 | E2E pin | `test('the snapshot mounts the appearance wire beside the theme', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_step_up_test.dart` | 204 | E2E pin | `jsonDecode(await res.readAsString())['error'],` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_worker_kobold_path_test.dart` | 66 | E2E pin | `test('settings GET exposes the worker GGUF separately from mouth', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/settings_worker_step_up_test.dart` | 161 | E2E pin | `jsonDecode(await res.readAsString())['error'],` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/setup_gate_test.dart` | 52 | E2E pin | `test('direct loopback without proxy headers is local', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/slash_commands_route_test.dart` | 89 | E2E pin | `return jsonDecode(await res.readAsString()) as List<dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/speed_test_relay_test.dart` | 197 | E2E pin | `test('the phone asks, starts, follows and ends the test the desktop runs, '` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/starter_worlds_routes_test.dart` | 107 | E2E pin | `final body = await res.readAsString();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/static_routes_scene_audio_test.dart` | 102 | E2E pin | `test('a scene sound is served whole as MP3', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/step_up_extra_gates_test.dart` | 36 | E2E pin | `test('worker GGUF / kcpps path change needs a password', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stoop_asset_token_session_test.dart` | 144 | E2E pin | `upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stoop_card_query_test.dart` | 59 | E2E pin | `expect(jsonDecode(await res.readAsString()), isA<Map>());` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stoop_import_kind_test.dart` | 74 | E2E pin | `test('payload type wins over a conflicting client hint on a character', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stoop_routes_test.dart` | 308 | E2E pin | `expect(await res.readAsString(), '{"error":"two_factor_required"}');` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stoop_socket_relay_auth_test.dart` | 116 | E2E pin | `upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stop_reason_phone_test.dart` | 141 | E2E pin | `return jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/story_facade_progress_test.dart` | 137 | E2E pin | `test('progress keeps coming from the pipeline the stage runs on', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/story_facade_test.dart` | 81 | E2E pin | `test('create → list → get → save → delete round-trips', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/story_reading_position_test.dart` | 55 | E2E pin | `test('a page turn keeps edits made after the reader opened', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/story_start_bridge_test.dart` | 50 | E2E pin | `test('a payload that never mentions them keeps the base values', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/story_world_facade_test.dart` | 337 | E2E pin | `File('assets/worlds/starter/greenhollow.fpworld').readAsStringSync(),` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stream_hub_coalescing_test.dart` | 91 | E2E pin | `test('a burst of tokens coalesces into ONE frame, flushed before done',` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/stream_hub_test.dart` | 125 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/support/chargen_relay.dart` | 215 | E2E pin | `final text = await res.readAsString();` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/tailscale_login_step_up_test.dart` | 95 | E2E pin | `jsonDecode(await res.readAsString())['error'],` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/thumbnail_gate_test.dart` | 57 | E2E pin | `test('a failed generation releases the gate for the next request', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/token_alts_route_test.dart` | 109 | E2E pin | `return (res.statusCode, jsonDecode(await res.readAsString()));` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/totp_service_test.dart` | 43 | E2E pin | `test('generateSecret returns a non-empty base32 secret', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/tunnels_test.dart` | 67 | E2E pin | `test('extracts MagicDNS name (trailing dot trimmed), IP, running', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/voice_enable_test.dart` | 219 | E2E pin | `final body = jsonDecode(await res.readAsString()) as Map;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/voice_facade_test.dart` | 45 | E2E pin | `test('status reflects storage flags + STT availability', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/web_server_abandoned_start_test.dart` | 91 | E2E pin | `test('a start abandoned mid-bind never publishes its socket', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/web_server_rebind_test.dart` | 135 | E2E pin | `test('a swapped database rebinds the running server instead of 500ing',` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/web_server_start_failure_test.dart` | 117 | E2E pin | `test('classifies EADDRINUSE on all three platforms', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/web_server_story_pipeline_test.dart` | 143 | E2E pin | `test('after a backend switch the running server uses the new story '` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/world_blank_name_test.dart` | 127 | E2E pin | `jsonDecode(await res.readAsString()) as Map<String, dynamic>,` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/world_export_filename_test.dart` | 91 | E2E pin | `final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/world_facade_climate_test.dart` | 271 | E2E pin | `test(` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/world_facade_test.dart` | 430 | E2E pin | `test('create / detail / rename / delete', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/world_from_wiki_book_fields_test.dart` | 35 | E2E pin | `test('from-wiki save carries recursion, depth, and token budget', () {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/web/world_from_wiki_tools_gate_test.dart` | 279 | E2E pin | `test('not running: the phone is told to start the model first', () async {` | web_ui/e2e/sweep.spec.ts + journeys.spec.ts (real relay) |
| `test/services/world_from_wiki/world_craft_mechanics_test.dart` | 171 | fake LLM | `test('era / hub / leaf / crown field recipe', () {` | fake LLM receipt |
| `test/services/world_from_wiki/world_from_character_source_test.dart` | 526 | fake LLM | `test('chips a chat under 40 as too short and under 100 as short', () {` | fake LLM receipt |
| `test/services/world_from_wiki/world_from_wiki_budget_test.dart` | 255 | fake LLM | `test('0 follows the chat, a pick wins, nothing goes under the floor', () {` | fake LLM receipt |
| `test/services/world_from_wiki/world_from_wiki_depth_test.dart` | 154 | fake LLM | `test('full is the default and quick runs no review loops', () {` | fake LLM receipt |
| `test/services/world_from_wiki/world_from_wiki_hold_test.dart` | 152 | fake LLM | `test('climate on + miss does not stamp Temperate', () {` | fake LLM receipt |
| `test/services/world_from_wiki/world_from_wiki_test.dart` | 2774 | fake LLM | `test('chat clerk cap is still 3', () {` | fake LLM receipt |
| `test/services/world_from_wiki/world_review_loop_test.dart` | 274 | fake LLM | `test(` | fake LLM receipt |
| `test/ui/ambition_step_display_test.dart` | 254 | widget test | `testWidgets('shows the open quest under the ambition it climbs', (` | deleted widget test |
| `test/ui/avatar_creation/avatar_creation_controller_test.dart` | 585 | widget test | `testWidgets('clicking the saved portrait opens it full size', (` | deleted widget test |
| `test/ui/avatar_creation/avatar_pack_plan_test.dart` | 176 | widget test | `test('an Edit graph that is not ready stops the pack with the reason, '` | deleted widget test |
| `test/ui/avatar_creation/avatar_prompt_rules_test.dart` | 106 | widget test | `test(` | deleted widget test |
| `test/ui/avatar_creation/avatar_studio_line_test.dart` | 120 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/avatar_gallery_io_test.dart` | 45 | widget test | `test('recognizes emotion-named files at the root', () {` | deleted widget test |
| `test/ui/avatar_gallery_replace_portrait_test.dart` | 200 | widget test | `test(` | deleted widget test |
| `test/ui/border_painters_hit_test_test.dart` | 63 | widget test | `testWidgets('a button under a Positioned.fill border overlay stays tappable',` | deleted widget test |
| `test/ui/character_creator/creator_checks_before_stopping_test.dart` | 127 | widget test | `test('a model that is not one: the running engine is not stopped, and the '` | deleted widget test |
| `test/ui/character_creator/creator_context_box_follows_preset_test.dart` | 69 | widget test | `testWidgets('choosing a preset shows its context in the box, and clearing '` | deleted widget test |
| `test/ui/character_creator/creator_finish_lands_home_test.dart` | 196 | widget test | `testWidgets('Save & Finish from User Personas lands on Home', (tester) async {` | deleted widget test |
| `test/ui/character_creator/creator_greetings_step_test.dart` | 957 | widget test | `testWidgets('Greetings: every mode, steer, stop, delete, add, the cap, and '` | deleted widget test |
| `test/ui/character_creator/creator_hint_field_debounce_test.dart` | 110 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/character_creator/creator_interview_card_test.dart` | 646 | widget test | `testWidgets('the card sits directly after the card that holds the voice '` | deleted widget test |
| `test/ui/character_creator/creator_lore_and_concept_test.dart` | 188 | widget test | `test('attached world lore still reaches the prompt when the local context '` | deleted widget test |
| `test/ui/character_creator/creator_mode_persist_test.dart` | 41 | widget test | `test('every creator mode survives a save/load round-trip', () async {` | deleted widget test |
| `test/ui/character_creator/creator_modes_test.dart` | 974 | widget test | `test('guided mode joins labeled fields into the concept and OMITS NSFW '` | deleted widget test |
| `test/ui/character_creator/creator_nav_lock_test.dart` | 115 | widget test | `testWidgets('Back and Next lock while a generation is running', (` | deleted widget test |
| `test/ui/character_creator/creator_persona_seed_test.dart` | 62 | widget test | `test('a persona seed lands on Quick mode over a saved draft', () async {` | deleted widget test |
| `test/ui/character_creator/creator_save_order_test.dart` | 61 | widget test | `test('a save started during another never ends on the older text', () async {` | deleted widget test |
| `test/ui/character_creator/creator_shows_loaded_model_test.dart` | 102 | widget test | `test('with a preset that owns another model, the creator shows that '` | deleted widget test |
| `test/ui/character_creator/creator_templates_test.dart` | 589 | widget test | `testWidgets('the Mode step lists yours newest first, then Tsundere and '` | deleted widget test |
| `test/ui/character_creator/creator_typing_store_writes_test.dart` | 416 | widget test | `testWidgets('Quick: typing in any box does not rewrite the whole wizard', (` | deleted widget test |
| `test/ui/character_creator/guided_helper_headroom_test.dart` | 67 | widget test | `test(` | deleted widget test |
| `test/ui/character_creator/realism_step_porch_life_ungated_test.dart` | 315 | widget test | `testWidgets('engine off keeps Porch Life and hides engine-only seeds', (` | deleted widget test |
| `test/ui/character_creator/setup_backend_picker_custom_test.dart` | 132 | widget test | `testWidgets('a custom server lights the Custom chip and shows its address', (` | deleted widget test |
| `test/ui/character_creator/setup_backend_picker_test.dart` | 74 | widget test | `testWidgets('remote API shows OpenRouter / Nano-GPT / LM Studio', (` | deleted widget test |
| `test/ui/character_creator/setup_step_model_pick_is_its_own_test.dart` | 114 | widget test | `testWidgets('picking a model keeps it on the step and leaves chat\'s '` | deleted widget test |
| `test/ui/character_creator/setup_step_preset_kept_for_its_model_test.dart` | 174 | widget test | `testWidgets('a preset from the list that names model B, with model A in '` | deleted widget test |
| `test/ui/character_creator/world_from_wiki_book_test.dart` | 122 | widget test | `testWidgets('four cards; a depth tile and a context pill write the stored '` | deleted widget test |
| `test/ui/character_creator/world_from_wiki_gate_test.dart` | 229 | widget test | `testWidgets('a model that is not running says so; once it runs, Next asks '` | deleted widget test |
| `test/ui/character_creator/world_from_wiki_places_review_test.dart` | 76 | widget test | `testWidgets('the shelf groups signed-candidates by place and offers '` | deleted widget test |
| `test/ui/character_creator/world_from_wiki_review_test.dart` | 150 | widget test | `testWidgets('the scout\'s shelf lands with every card signed; an untick '` | deleted widget test |
| `test/ui/character_creator/world_from_wiki_review_world_test.dart` | 364 | widget test | `testWidgets('each entry shows the reviewer\'s verdict; Keep pins it, Drop '` | deleted widget test |
| `test/ui/character_creator/world_from_wiki_write_test.dart` | 129 | widget test | `testWidgets('Stop is on the write step and aborts the engine', (` | deleted widget test |
| `test/ui/chat_components/ambient/ambient_stage_effects_test.dart` | 347 | widget test | `testWidgets('effects mount at Tint and effects and leave at Tint only', (` | deleted widget test |
| `test/ui/chat_components/ambient/ambient_stage_test.dart` | 302 | widget test | `testWidgets('mounts the stage with the scene and leaves focus alone', (` | deleted widget test |
| `test/ui/chat_components/ambient/scene_backdrop_layer_test.dart` | 147 | widget test | `testWidgets('the first picture shows at once on a game that does not tick', (` | deleted widget test |
| `test/ui/chat_components/ambient/scene_sound_host_test.dart` | 127 | widget test | `testWidgets('a storm plays its loop and the stage\'s flash brings thunder', (` | deleted widget test |
| `test/ui/chat_components/boons_bogies_receipt_jump_test.dart` | 179 | widget test | `testWidgets('a boon receipt chip in the sidebar seeks the transcript', (` | deleted widget test |
| `test/ui/chat_components/bubble_host_test.dart` | 216 | widget test | `testWidgets('your bubble keeps your colour and font mid-turn', (` | deleted widget test |
| `test/ui/chat_components/cast_roster_chip_test.dart` | 99 | widget test | `testWidgets('lite chip shows a tappable Promote and no GUEST label', (` | deleted widget test |
| `test/ui/chat_components/chat_composer_hint_reason_test.dart` | 38 | widget test | `test('with no connection the reason is the hint', () {` | deleted widget test |
| `test/ui/chat_components/chat_composer_hint_test.dart` | 30 | widget test | `test('shows No API connection when the backend is down', () {` | deleted widget test |
| `test/ui/chat_components/chat_open_late_growth_test.dart` | 116 | widget test | `testWidgets('control: no late content lands on latest', (tester) async {` | deleted widget test |
| `test/ui/chat_components/chat_scroll_up_hold_test.dart` | 142 | widget test | `testWidgets('revealing older rows keeps the reader in place', (tester) async {` | deleted widget test |
| `test/ui/chat_components/clock_only_reply_no_realism_chips_test.dart` | 40 | widget test | `testWidgets('a clock-only reply shows its time and no bond or trust', (` | deleted widget test |
| `test/ui/chat_components/composer_draft_keeper_test.dart` | 166 | widget test | `testWidgets('a half-typed line comes back after the page dies', (` | deleted widget test |
| `test/ui/chat_components/director_turn_buttons_test.dart` | 195 | widget test | `testWidgets('Pause sits exactly where Play was and the same click pauses', (` | deleted widget test |
| `test/ui/chat_components/edit_own_message_no_thinking_test.dart` | 69 | widget test | `testWidgets('editing your own message shows no Thinking section', (` | deleted widget test |
| `test/ui/chat_components/expandable_sidebar_text_test.dart` | 45 | widget test | `testWidgets('long text clamps then expands on tap', (tester) async {` | deleted widget test |
| `test/ui/chat_components/feelings_unscored_chip_test.dart` | 52 | widget test | `testWidgets('a failed judge shows "not scored", not "unchanged"', (` | deleted widget test |
| `test/ui/chat_components/generation_status_held_test.dart` | 81 | widget test | `testWidgets('a reply waiting for the speed test says what it waits for', (` | deleted widget test |
| `test/ui/chat_components/group_away_on_cast_chip_test.dart` | 437 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/group_member_switches_sidebar_test.dart` | 248 | widget test | `testWidgets('the header Realism switch flips only the tapped member', (` | deleted widget test |
| `test/ui/chat_components/group_objectives_panel_test.dart` | 54 | widget test | `testWidgets('a new card instance for the same member does not strand the '` | deleted widget test |
| `test/ui/chat_components/group_sidebar_matches_one_to_one_test.dart` | 564 | widget test | `testWidgets('tapping a cast chip swaps Character State to that member', (` | deleted widget test |
| `test/ui/chat_components/group_think_timer_test.dart` | 61 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/impersonate_status_test.dart` | 86 | widget test | `testWidgets('Impersonate puts no thinking timer on the last reply', (` | deleted widget test |
| `test/ui/chat_components/journal_ui_test.dart` | 541 | widget test | `testWidgets('shows count, freshest preview rows, and the pin marker', (` | deleted widget test |
| `test/ui/chat_components/live_thought_body_test.dart` | 59 | widget test | `testWidgets('followLatest jumps to the newest think tokens', (tester) async {` | deleted widget test |
| `test/ui/chat_components/memory_panel_overflow_test.dart` | 133 | widget test | `testWidgets('MemoryPanel controls do not overflow at $width', (` | deleted widget test |
| `test/ui/chat_components/mention_autocomplete_test.dart` | 58 | widget test | `test('bare @ at start opens with an empty prefix', () {` | deleted widget test |
| `test/ui/chat_components/message_bubble_chip_reachability_test.dart` | 230 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/message_bubble_reprocess_gate_test.dart` | 130 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/message_confirms_warm_test.dart` | 132 | widget test | `testWidgets('under a nested Navigator, $title Cancel closes only the '` | deleted widget test |
| `test/ui/chat_components/message_jump_test.dart` | 111 | widget test | `testWidgets('jumpToMessage seeks a distant unbuilt bubble into view',` | deleted widget test |
| `test/ui/chat_components/message_jump_top_test.dart` | 56 | widget test | `testWidgets('a tall cited message lands with its top in view', (` | deleted widget test |
| `test/ui/chat_components/message_key_scope_test.dart` | 93 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/message_numbers_layout_test.dart` | 105 | widget test | `testWidgets('first message is #1, and each bubble counts up', (tester) async {` | deleted widget test |
| `test/ui/chat_components/mood_on_character_test.dart` | 259 | widget test | `testWidgets('a quiet spec is the bare child; a mood paints a ring', (` | deleted widget test |
| `test/ui/chat_components/needs_bars_follow_gate_test.dart` | 82 | widget test | `testWidgets('sidebar: ${c.label} → bars ${c.shows ? 'show' : 'hidden'}', (` | deleted widget test |
| `test/ui/chat_components/needs_bars_without_realism_test.dart` | 69 | widget test | `testWidgets('1:1 Needs bars hide when Realism is off even if Needs is on', (` | deleted widget test |
| `test/ui/chat_components/objective_check_skip_button_test.dart` | 33 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/open_section_apply_test.dart` | 292 | widget test | `testWidgets('journal collapses Character State and expands Journal header', (` | deleted widget test |
| `test/ui/chat_components/passage_of_time_settings_toggle_test.dart` | 77 | widget test | `testWidgets('chat-settings has no Passage of Time toggle', (tester) async {` | deleted widget test |
| `test/ui/chat_components/pockets_gate_line_test.dart` | 219 | widget test | `testWidgets('the line shows the stored switch and no dialog on the row', (` | deleted widget test |
| `test/ui/chat_components/pockets_row_test.dart` | 58 | widget test | `testWidgets('empty worn still shows Wearing when onAdd is set', (` | deleted widget test |
| `test/ui/chat_components/reading_size_test.dart` | 323 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/recap_last_read_line_test.dart` | 52 | widget test | `testWidgets('no recap: no claim that it was updated', (tester) async {` | deleted widget test |
| `test/ui/chat_components/regen_critique_field_test.dart` | 198 | widget test | `testWidgets('field is hidden until Regen is tapped', (tester) async {` | deleted widget test |
| `test/ui/chat_components/regen_dialog_press_again_test.dart` | 80 | widget test | `testWidgets('pressing the shortcut again regenerates with no reason', (` | deleted widget test |
| `test/ui/chat_components/regen_dialog_shortcut_test.dart` | 137 | widget test | `testWidgets('the chord with ${enter.keyLabel} regenerates with the note', (` | deleted widget test |
| `test/ui/chat_components/regen_lookup_dialog_test.dart` | 102 | widget test | `testWidgets('no sources means no lookup row', (tester) async {` | deleted widget test |
| `test/ui/chat_components/reply_inspect_prompt_test.dart` | 91 | widget test | `testWidgets('a reply with a record opens its own prompt', (tester) async {` | deleted widget test |
| `test/ui/chat_components/same_name_persona_avatar_test.dart` | 197 | widget test | `testWidgets('a line saved before the stamp shows the chat\'s own Sam, '` | deleted widget test |
| `test/ui/chat_components/selectable_banner_test.dart` | 56 | widget test | `testWidgets('banner sentence is selectable', (tester) async {` | deleted widget test |
| `test/ui/chat_components/selectable_bubble_body_test.dart` | 104 | widget test | `testWidgets('StyledChatMessage does not own a SelectionArea', (tester) async {` | deleted widget test |
| `test/ui/chat_components/settings_menu_item_theme_test.dart` | 45 | widget test | `testWidgets('light mode uses dark ink (not white-on-paper)', (t) async {` | deleted widget test |
| `test/ui/chat_components/sidebar_lock_test.dart` | 188 | widget test | `testWidgets('the lock stops drags, Reset still works while locked, and '` | deleted widget test |
| `test/ui/chat_components/sidebar_multires_layout_test.dart` | 439 | widget test | `testWidgets('TimeStrip at a tight width keeps Morning, clock, and date whole', (` | deleted widget test |
| `test/ui/chat_components/sidebar_reorder_test.dart` | 364 | widget test | `testWidgets('grip drag reorders a top-level section, the order survives '` | deleted widget test |
| `test/ui/chat_components/sidebar_width_env_test.dart` | 29 | widget test | `test('SIDEBAR_WIDTH omit/default stays product 300', () {` | deleted widget test |
| `test/ui/chat_components/standalone_clock_strip_test.dart` | 66 | widget test | `testWidgets('engine off + PoT on → the strip is visible', (tester) async {` | deleted widget test |
| `test/ui/chat_components/stopped_reply_notice_test.dart` | 245 | widget test | `testWidgets('Stop this reply leaves a notice that stays, and Try again '` | deleted widget test |
| `test/ui/chat_components/suggested_action_fills_composer_test.dart` | 144 | widget test | `testWidgets('tapping a suggestion fills the message box, does not send', (` | deleted widget test |
| `test/ui/chat_components/thought_toggle_chat_live_test.dart` | 123 | widget test | `testWidgets('global generate does not expand a finished prior Thought', (` | deleted widget test |
| `test/ui/chat_components/thought_toggle_live_test.dart` | 67 | widget test | `testWidgets('chevron collapses live thinking; timer stays', (tester) async {` | deleted widget test |
| `test/ui/chat_components/today_line_mount_test.dart` | 83 | widget test | `testWidgets('TimeStrip stays; TodayLine is not under it', (tester) async {` | deleted widget test |
| `test/ui/chat_components/today_line_test.dart` | 86 | widget test | `testWidgets('planner on does not park Today under TimeStrip', (tester) async {` | deleted widget test |
| `test/ui/chat_components/token_alternatives_pick_test.dart` | 168 | widget test | `testWidgets('pick a word the model weighed and the reply is rewritten '` | deleted widget test |
| `test/ui/chat_components/tool_calling_pill_saved_test.dart` | 171 | widget test | `testWidgets('a kept "yes" says it is saved, and a tap asks the model and '` | deleted widget test |
| `test/ui/chat_components/transcript_auto_scroll_test.dart` | 11 | widget test | `final input = File('lib/ui/pages/chat_page.input.dart').readAsStringSync();` | deleted widget test |
| `test/ui/chat_components/transcript_batch_prepend_test.dart` | 91 | widget test | `testWidgets('prepend helper adds a settled max delta once', (tester) async {` | deleted widget test |
| `test/ui/chat_components/transcript_follow_stream_test.dart` | 155 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chat_components/transcript_head_identity_test.dart` | 45 | widget test | `test('rows added below with a repeated last line are not older history', () {` | deleted widget test |
| `test/ui/chat_components/transcript_identity_rebuild_test.dart` | 142 | widget test | `testWidgets('a leftover open pin is the gen chase (jumpTo newest)', (` | deleted widget test |
| `test/ui/chat_components/transcript_same_reply_append_test.dart` | 66 | widget test | `testWidgets('a repeated reply landing with its prompt keeps the first '` | deleted widget test |
| `test/ui/chat_components/transcript_stream_scroll_test.dart` | 247 | widget test | `testWidgets('open/load pins a forward list to newest once', (tester) async {` | deleted widget test |
| `test/ui/chat_components/transcript_window_test.dart` | 126 | widget test | `test('opening a long chat mounts the latest lines, not the start', () {` | deleted widget test |
| `test/ui/chat_components/user_bubble_dialogue_contrast_test.dart` | 230 | widget test | `testWidgets('default dialogue tint is re-tinted to read on a green '` | deleted widget test |
| `test/ui/chat_components/user_messages_on_right_test.dart` | 92 | widget test | `testWidgets('off (the default): the user row is laid out like the '` | deleted widget test |
| `test/ui/chat_components/wiki_picker_test.dart` | 83 | widget test | `testWidgets('hidden when nothing is saved and this chat has no URL', (` | deleted widget test |
| `test/ui/chat_components/zero_realism_delta_chip_test.dart` | 47 | widget test | `testWidgets('a recorded zero bond and trust stay on the bubble', (` | deleted widget test |
| `test/ui/chat_evaluation_progress_test.dart` | 205 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/chip_list_editor_test.dart` | 136 | widget test | `testWidgets('adds a phrase and shows it as a chip', (tester) async {` | deleted widget test |
| `test/ui/dialogs/byaf_import_dialog_portrait_test.dart` | 81 | widget test | `testWidgets('the preview portrait survives its temp extract being deleted', (` | deleted widget test |
| `test/ui/dialogs/chat_settings_preset_row_test.dart` | 116 | widget test | `testWidgets('a preset loads into the chat\'s own values and Follow the '` | deleted widget test |
| `test/ui/dialogs/chat_to_story_dialog_test.dart` | 150 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/dialogs/city96_loader_dialog_test.dart` | 82 | widget test | `testWidgets('Update loader answers yes', (tester) async {` | deleted widget test |
| `test/ui/dialogs/climate_editor_layout_test.dart` | 208 | widget test | `testWidgets('renders °C by default with no overflow at spec size', (` | deleted widget test |
| `test/ui/dialogs/data_bank_entry_word_count_test.dart` | 37 | widget test | `testWidgets('tile shows the real word count of the entry', (tester) async {` | deleted widget test |
| `test/ui/dialogs/export_persona_button_test.dart` | 43 | widget test | `testWidgets('Export button paints porch amber with inkOn foreground', (` | deleted widget test |
| `test/ui/dialogs/group_member_baseline_seed_test.dart` | 105 | widget test | `test('writes the engine key names, not the card-ext ones', () {` | deleted widget test |
| `test/ui/dialogs/group_needs_reset_test.dart` | 124 | widget test | `test(` | deleted widget test |
| `test/ui/dialogs/image_crop_dialog_test.dart` | 202 | widget test | `testWidgets('save with the default full-image box returns the image '` | deleted widget test |
| `test/ui/dialogs/import_character_lore_avatar_memo_test.dart` | 82 | widget test | `testWidgets('the character-lore picker stats each avatar once, not per '` | deleted widget test |
| `test/ui/dialogs/journal_item_category_test.dart` | 58 | widget test | `testWidgets('editing a belongings card does not crash the category '` | deleted widget test |
| `test/ui/dialogs/journal_timeline_tab_test.dart` | 116 | widget test | `testWidgets('desktop Our Story counts the days down from the latest', (` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_actions_test.dart` | 198 | widget test | `testWidgets('Duplicate asks before it drops edits, and tells Settings the '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_batch_timing_test.dart` | 231 | widget test | `testWidgets('a measured setting changed by hand is not measured any more: '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_boxes_test.dart` | 146 | widget test | `testWidgets('a wrong entry gives way when the form moves the number: '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_context_ceiling_test.dart` | 116 | widget test | `testWidgets('an 8k model: the slider stops at 8,192, with the warning', (` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_draft_test.dart` | 130 | widget test | `testWidgets('a model with draft heads: they are offered, and what is set '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_flash_cache_test.dart` | 285 | widget test | `testWidgets('"New from my settings" with flash attention off and an 8-bit '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_kept_reload_test.dart` | 77 | widget test | `test('the saved preset is not chat\'s after a reload that was refused, and '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_load_test.dart` | 312 | widget test | `testWidgets('a wrong number typed in one preset is not carried to the '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_mmq_line_test.dart` | 138 | widget test | `test(` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_mmq_save_test.dart` | 101 | widget test | `return (jsonDecode(await file.readAsString()) as Map)` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_mmq_trial_test.dart` | 136 | widget test | `class _Running extends FakeKoboldService {` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_old_names_test.dart` | 187 | widget test | `jsonDecode(await file.readAsString()) as Map<String, dynamic>;` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_own_moe_test.dart` | 315 | widget test | `testWidgets('a placement edit beside the preset\'s own MoE setting asks '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_plain_words_swa_test.dart` | 110 | widget test | `testWidgets('a preset that says nothing about it: the plain words say what '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_reload_refusal_test.dart` | 176 | widget test | `testWidgets('Save and use now, refused: the dialog stays open with the '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_risky_trial_test.dart` | 100 | widget test | `class _Running extends FakeKoboldService {` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_save_test.dart` | 137 | widget test | `return jsonDecode(await file.readAsString());` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_silent_stays_silent_test.dart` | 131 | widget test | `testWidgets('on a model without a sliding window the file stays silent', (` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_sliding_window_left_test.dart` | 234 | widget test | `testWidgets('a preset that says nothing about sliding window shows the '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_sliding_window_test.dart` | 196 | widget test | `testWidgets('Save, Save and use now and the MMQ timing wait for the model '` | deleted widget test |
| `test/ui/dialogs/kcpps_editor_test.dart` | 233 | widget test | `testWidgets('the preset chat uses comes first, marked, and is opened', (` | deleted widget test |
| `test/ui/dialogs/kobold_update_dialog_test.dart` | 242 | widget test | `testWidgets('below the floor: the red box cannot be dismissed, and Update '` | deleted widget test |
| `test/ui/dialogs/lorebook_entry_dialog_test.dart` | 331 | widget test | `testWidgets('opens with Add title when creating new entry',` | deleted widget test |
| `test/ui/dialogs/message_edit_dialog_shortcut_test.dart` | 86 | widget test | `testWidgets('the chord with ${enter.keyLabel} saves the edit', (` | deleted widget test |
| `test/ui/dialogs/message_edit_dialog_test.dart` | 73 | widget test | `testWidgets('opens fullscreen editor and splits think from body',` | deleted widget test |
| `test/ui/dialogs/model_settings_dialog_interaction_test.dart` | 83 | widget test | `testWidgets('local backend mode renders the local panel', (tester) async {` | deleted widget test |
| `test/ui/dialogs/model_settings_model_list_start_test.dart` | 48 | widget test | `testWidgets('after a preset that names model B is cleared, the model list '` | deleted widget test |
| `test/ui/dialogs/model_settings_preset_kept_for_its_model_test.dart` | 164 | widget test | `testWidgets('picked from the list is kept for B, and picking A later '` | deleted widget test |
| `test/ui/dialogs/model_settings_signed_in_picker_test.dart` | 94 | widget test | `testWidgets('model list is fetched with the sign-in token when the key '` | deleted widget test |
| `test/ui/dialogs/model_settings_start_backend_test.dart` | 174 | widget test | `testWidgets('Start Backend starts the picked model and leaves a graphics '` | deleted widget test |
| `test/ui/dialogs/model_settings_start_keeps_saved_launch_settings_test.dart` | 140 | widget test | `testWidgets('the context a preset sets survives Start with Preset', (` | deleted widget test |
| `test/ui/dialogs/model_settings_worker_test.dart` | 127 | widget test | `testWidgets('dialog shows Realism evals under the chat stack (H0)', (` | deleted widget test |
| `test/ui/dialogs/persona_picker_dialog_test.dart` | 51 | widget test | `testWidgets('the new-chat picker marks the default persona, not whoever '` | deleted widget test |
| `test/ui/dialogs/persona_picker_recommended_test.dart` | 56 | widget test | `testWidgets('an import marks the persona the chat names as Recommended, '` | deleted widget test |
| `test/ui/dialogs/piper_catalog_fixture.dart` | 96 | widget test | `(no assertion line)` | deleted widget test |
| `test/ui/dialogs/place_move_dialog_test.dart` | 33 | widget test | `testWidgets('the copy body renders (chrome + title come from the '` | deleted widget test |
| `test/ui/dialogs/pocket_item_dialog_test.dart` | 177 | widget test | `testWidgets('Add quietly returns gift:false with the chosen section', (` | deleted widget test |
| `test/ui/dialogs/reprocess_feelings_choice_test.dart` | 121 | widget test | `testWidgets('both on offer: Needs is the default; Feelings re-scores the '` | deleted widget test |
| `test/ui/dialogs/reprocess_needs_dialog_enabled_test.dart` | 338 | widget test | `testWidgets('C1 Hygiene+Fun off: exactly the 5 enabled chips, the off '` | deleted widget test |
| `test/ui/dialogs/skip_confirm_dialog_test.dart` | 137 | widget test | `testWidgets('the guess is picked, the player picks 8 hours '` | deleted widget test |
| `test/ui/dialogs/tag_dialog_scroll_test.dart` | 67 | widget test | `testWidgets('eighty tags: Save stays on screen and nothing overflows', (` | deleted widget test |
| `test/ui/dialogs/tts_default_voice_label_test.dart` | 73 | widget test | `testWidgets('Default Voice names an installed voice the way the voice '` | deleted widget test |
| `test/ui/dialogs/tts_settings_dialog_interaction_test.dart` | 97 | widget test | `testWidgets('the engine selector walks all four engine sections', (` | deleted widget test |
| `test/ui/dialogs/ui_settings_dialog_interaction_test.dart` | 62 | widget test | `testWidgets('sections render and the color picker opens by real tap', (` | deleted widget test |
| `test/ui/dialogs/unsaved_edits_dialogs_test.dart` | 361 | widget test | `testWidgets('Escape with nothing changed closes without asking', (` | deleted widget test |
| `test/ui/dialogs/user_persona_dialog_birthday_test.dart` | 49 | widget test | `testWidgets('Speak as… create form has the birthday row', (tester) async {` | deleted widget test |
| `test/ui/dialogs/variant_kind_picker_test.dart` | 60 | widget test | `testWidgets('regen swipes are labeled Regen, not Greet', (tester) async {` | deleted widget test |
| `test/ui/dialogs/variant_picker_cards_test.dart` | 106 | widget test | `testWidgets('HTML comments do not appear; prose does', (tester) async {` | deleted widget test |
| `test/ui/dialogs/variant_picker_dialog_test.dart` | 39 | widget test | `testWidgets('tapping a row commits that index and closes', (tester) async {` | deleted widget test |
| `test/ui/dialogs/variant_picker_original_label_test.dart` | 49 | widget test | `testWidgets('picker shows Original and the visible-text count', (` | deleted widget test |
| `test/ui/dialogs/voice_browser_details_test.dart` | 84 | widget test | `testWidgets('a voice with no known gender shows no gender and no stray '` | deleted widget test |
| `test/ui/dialogs/voice_browser_row_order_test.dart` | 94 | widget test | `testWidgets('deleting a voice leaves every row where it was', (tester) async {` | deleted widget test |
| `test/ui/evaluation_minimize_anchor_test.dart` | 48 | widget test | `testWidgets('Minimize stays put when the live eval stream arrives', (` | deleted widget test |
| `test/ui/gen_preset_storage.dart` | 45 | widget test | `(no assertion line)` | deleted widget test |
| `test/ui/image_studio/civitai_base_picker_test.dart` | 43 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/civitai_install_test.dart` | 349 | widget test | `).readAsStringSync(),` | deleted widget test |
| `test/ui/image_studio/civitai_key_missing_test.dart` | 36 | widget test | `testWidgets('adult search with no key says so instead of doing nothing', (` | deleted widget test |
| `test/ui/image_studio/civitai_key_sheet_test.dart` | 51 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/civitai_key_unreadable_test.dart` | 152 | widget test | `testWidgets('the sheet shows the message, and search still works', (` | deleted widget test |
| `test/ui/image_studio/civitai_sheet_no_timer_test.dart` | 27 | widget test | `testWidgets('a sheet closed mid folder scan leaves no timer pending', (` | deleted widget test |
| `test/ui/image_studio/civitai_sheet_paging_test.dart` | 245 | widget test | `testWidgets('an empty first page goes on to the rows after it, and Load '` | deleted widget test |
| `test/ui/image_studio/civitai_sheet_stale_results_test.dart` | 118 | widget test | `testWidgets('picking another base clears the results', (tester) async {` | deleted widget test |
| `test/ui/image_studio/civitai_sheet_test.dart` | 496 | widget test | `testWidgets('Replace then an empty Search does not delete the key', (` | deleted widget test |
| `test/ui/image_studio/current_portrait_launch_test.dart` | 88 | widget test | `testWidgets('pack launch uses the replacement card portrait', (tester) async {` | deleted widget test |
| `test/ui/image_studio/draw_things_desk_catalog_test.dart` | 251 | widget test | `testWidgets('Draw Things shows its diffusion count and listed LoRAs', (` | deleted widget test |
| `test/ui/image_studio/edit_view_desk_test.dart` | 77 | widget test | `testWidgets('a running edit shows progress on the stove', (tester) async {` | deleted widget test |
| `test/ui/image_studio/expression_pack_dialog_test.dart` | 237 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/expression_prompt_rules_editor_test.dart` | 171 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/expression_prompt_rules_pack_journey_test.dart` | 369 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/expression_workspace_review_test.dart` | 250 | widget test | `testWidgets('workspace can discard a stopped phone pack and keep its draft', (` | deleted widget test |
| `test/ui/image_studio/expression_workspace_test.dart` | 381 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/gguf_support_confirmation_live_test.dart` | 98 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/image_batch_expression_options_test.dart` | 72 | widget test | `testWidgets('full batch skips existing expressions and freezes local rules', (` | deleted widget test |
| `test/ui/image_studio/image_batch_navigation_test.dart` | 108 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/image_batch_recovery_test.dart` | 168 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/image_batch_redo_source_test.dart` | 100 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/image_batch_review_regressions_test.dart` | 302 | widget test | `testWidgets('settings changes during preparation refuse the entire pass', (` | deleted widget test |
| `test/ui/image_studio/image_batch_workspace_test.dart` | 190 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/image_studio/prompt_rules_reroll_journey_test.dart` | 114 | widget test | `testWidgets('seed-only reroll keeps later prompt rules active', (` | deleted widget test |
| `test/ui/image_studio/remote_image_host_chips_test.dart` | 145 | widget test | `testWidgets('every host tile can be picked and says if a key is ready', (` | deleted widget test |
| `test/ui/image_studio/studio_comfy_address_test.dart` | 150 | widget test | `testWidgets('a valid address is saved on submit, with a scheme, and tested', (` | deleted widget test |
| `test/ui/image_studio/studio_desk_a1111_refresh_test.dart` | 122 | widget test | `testWidgets('a re-check asks first, so a file downloaded since is listed', (` | deleted widget test |
| `test/ui/image_studio/studio_desk_comfy_find_test.dart` | 184 | widget test | `testWidgets('ComfyUI that comes up later is found, and said once each way', (` | deleted widget test |
| `test/ui/image_studio/studio_desk_comfy_restart_test.dart` | 143 | widget test | `testWidgets('a closed ComfyUI is noticed within 30 s, and its restart on '` | deleted widget test |
| `test/ui/image_studio/studio_desk_not_ready_test.dart` | 245 | widget test | `testWidgets(description, (tester) {` | deleted widget test |
| `test/ui/image_studio/studio_desk_settings_test.dart` | 256 | widget test | `testWidgets('is chosen from the desk and saved', (tester) async {` | deleted widget test |
| `test/ui/image_studio/studio_desk_state_test.dart` | 864 | widget test | `testWidgets(description, (tester) {` | deleted widget test |
| `test/ui/image_studio/studio_desk_test.dart` | 120 | widget test | `testWidgets('the studio desk keeps Generate off until a model is saved', (` | deleted widget test |
| `test/ui/image_studio/studio_dialog_desk_test.dart` | 442 | widget test | `testWidgets('wide dialog is the two-column desk', (tester) async {` | deleted widget test |
| `test/ui/image_studio/studio_graph_filter_test.dart` | 75 | widget test | `testWidgets('Change graph hides premades that cannot load the model', (` | deleted widget test |
| `test/ui/image_studio/studio_lora_groups_test.dart` | 76 | widget test | `testWidgets('local LoRAs are listed by base model with no search', (` | deleted widget test |
| `test/ui/image_studio/studio_lora_strength_test.dart` | 26 | widget test | `testWidgets('a filled LoRA slot shows its strength on the slider', (` | deleted widget test |
| `test/ui/image_studio/studio_model_sheet_test.dart` | 176 | widget test | `testWidgets('a file that looks wrong is shown, not hidden', (tester) async {` | deleted widget test |
| `test/ui/image_studio/studio_output_column_test.dart` | 78 | widget test | `testWidgets('wide desk shows the picture under Expression pack', (` | deleted widget test |
| `test/ui/image_studio/studio_recent_shelf_test.dart` | 341 | widget test | `testWidgets('pictures kept before the Studio opened come back on tap', (` | deleted widget test |
| `test/ui/image_studio/studio_restore_style_test.dart` | 11 | widget test | `test('a saved style the desk lists is restored', () {` | deleted widget test |
| `test/ui/image_studio/studio_write_it_test.dart` | 83 | widget test | `testWidgets('Write it for me answers, and the box is left as it was', (` | deleted widget test |
| `test/ui/image_studio/workspace_description_guard_test.dart` | 24 | widget test | `testWidgets('Create pack crafts an empty prompt before making images', (` | deleted widget test |
| `test/ui/pages/async_ui_teardown_guards_test.dart` | 76 | widget test | `String _read(String path) => File(path).readAsStringSync();` | deleted widget test |
| `test/ui/pages/backups_page_dialogs_test.dart` | 257 | widget test | `testWidgets('Delete: Cancel closes only the dialog, Delete removes it', (` | deleted widget test |
| `test/ui/pages/character_editors_unsaved_test.dart` | 207 | widget test | `testWidgets('back from an untouched card leaves without asking', (` | deleted widget test |
| `test/ui/pages/character_title_ui_test.dart` | 184 | widget test | `testWidgets('sits under Name, shows the card\'s title, and Save writes '` | deleted widget test |
| `test/ui/pages/chat_impersonate_teardown_test.dart` | 86 | widget test | `testWidgets('leaving the chat mid-Impersonate does not write its input box', (` | deleted widget test |
| `test/ui/pages/chat_page_app_bar_test.dart` | 38 | widget test | `testWidgets('a 1:1 chat header shows the name without a cut of the '` | deleted widget test |
| `test/ui/pages/chat_stream_rebuild_scope_test.dart` | 93 | widget test | `testWidgets('streamed text rebuilds the transcript, not the composer or '` | deleted widget test |
| `test/ui/pages/create_group_after_restore_test.dart` | 274 | widget test | `testWidgets('after a restore, Create Group writes the group and its members '` | deleted widget test |
| `test/ui/pages/create_group_chat_page_interaction_test.dart` | 891 | widget test | `testWidgets('the split wizard walks all eight steps by real taps', (` | deleted widget test |
| `test/ui/pages/create_group_default_name_test.dart` | 95 | widget test | `testWidgets('the Group Name follows the roster until the user types one', (` | deleted widget test |
| `test/ui/pages/create_group_member_needs_pace_test.dart` | 102 | widget test | `testWidgets('create-group member card Pace and per-need switches are live', (` | deleted widget test |
| `test/ui/pages/create_group_roster_macros_test.dart` | 73 | widget test | `testWidgets('the roster preview resolves {{char}} and {{user}}', (` | deleted widget test |
| `test/ui/pages/edit_character_add_greeting_test.dart` | 64 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/pages/edit_character_identity_save_test.dart` | 187 | widget test | `testWidgets('wardrobe typed on an ordinary card survives Save', (` | deleted widget test |
| `test/ui/pages/edit_character_lorebook_export_picker_test.dart` | 180 | widget test | `testWidgets('default export writes every entry', (tester) async {` | deleted widget test |
| `test/ui/pages/edit_character_lorebook_export_test.dart` | 154 | widget test | `testWidgets('Export file writes world-info JSON the importer can read', (` | deleted widget test |
| `test/ui/pages/edit_character_page_interaction_test.dart` | 421 | widget test | `testWidgets('every tab of the split editor renders its part and takes taps', (` | deleted widget test |
| `test/ui/pages/edit_character_save_toast_test.dart` | 87 | widget test | `testWidgets('the save toast can be read in ${brightness.name} mode', (` | deleted widget test |
| `test/ui/pages/edit_character_silent_needs_test.dart` | 128 | widget test | `testWidgets('a silent card shows the global (on) and saves silent', (` | deleted widget test |
| `test/ui/pages/edit_character_voice_save_test.dart` | 127 | widget test | `testWidgets('the Details tab shows a Voice card — the override is no longer '` | deleted widget test |
| `test/ui/pages/edit_group_page_interaction_test.dart` | 469 | widget test | `testWidgets('all four tabs render, take edits, and Save round-trips', (` | deleted widget test |
| `test/ui/pages/edit_group_page_test.dart` | 217 | widget test | `testWidgets('the Details sections come in the spec order, over the four '` | deleted widget test |
| `test/ui/pages/edit_group_unreadable_lore_test.dart` | 105 | widget test | `testWidgets('the tab says the book cannot be read', (tester) async {` | deleted widget test |
| `test/ui/pages/edit_group_unsaved_test.dart` | 133 | widget test | `testWidgets('back from an untouched group leaves without asking', (` | deleted widget test |
| `test/ui/pages/group_member_edits_save_test.dart` | 1198 | widget test | `testWidgets('Edit Character on a group member saves to the member\'s '` | deleted widget test |
| `test/ui/pages/home/chat_history_dialog_test.dart` | 70 | widget test | `testWidgets('shows session rows', (tester) async {` | deleted widget test |
| `test/ui/pages/home/enhance_copy_greeting_recipe_test.dart` | 166 | widget test | `testWidgets('taken greetings bring the recipe Enhance wrote them with', (` | deleted widget test |
| `test/ui/pages/home/enhance_lorebook_append_test.dart` | 20 | widget test | `test('mergeLorebookEntries appends and replaces by name', () {` | deleted widget test |
| `test/ui/pages/home/enhance_porch_review_test.dart` | 256 | widget test | `testWidgets('Porch Life proposal shows Before vs After with Use this on', (` | deleted widget test |
| `test/ui/pages/home/enhance_ui_test.dart` | 130 | widget test | `testWidgets('contains AI Enhance between Edit and Avatar Gallery', (` | deleted widget test |
| `test/ui/pages/home/enhance_wizard_test.dart` | 246 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/pages/home/home_drop_await_test.dart` | 70 | widget test | `testWidgets('HomeDropZone keeps _busy until onDrop Future finishes', (` | deleted widget test |
| `test/ui/pages/home/home_drop_import_test.dart` | 108 | widget test | `test('routes a PNG card into the character import list', () {` | deleted widget test |
| `test/ui/pages/home/home_drop_journey_test.dart` | 104 | widget test | `testWidgets('a card dropped on the empty library is imported', (` | deleted widget test |
| `test/ui/pages/home/home_drop_zone_test.dart` | 73 | widget test | `testWidgets('HomeDropHighlight uses the library drop copy', (tester) async {` | deleted widget test |
| `test/ui/pages/home/home_grid_toolbar_overflow_test.dart` | 366 | widget test | `testWidgets('no overflow at content width $width', (tester) async {` | deleted widget test |
| `test/ui/pages/home/home_listener_teardown_test.dart` | 126 | widget test | `testWidgets('leaving Home unsubscribes it from every app-scoped notifier', (` | deleted widget test |
| `test/ui/pages/home/home_manage_chats_journey_test.dart` | 51 | widget test | `testWidgets('Manage Chats → Start New Chat asks for a persona, then opens '` | deleted widget test |
| `test/ui/pages/home/home_page_harness.dart` | 169 | widget test | `(no assertion line)` | deleted widget test |
| `test/ui/pages/home/home_search_scope_menu_test.dart` | 71 | widget test | `testWidgets('the top level has a scope menu: Everywhere or Top level only', (` | deleted widget test |
| `test/ui/pages/home/home_tap_journey_test.dart` | 153 | widget test | `testWidgets('a card tap opens the chat screen first, then loads the chat', (` | deleted widget test |
| `test/ui/pages/home/library_box_autoscroll_test.dart` | 47 | widget test | `testWidgets('a box at the bottom edge scrolls the grid and keeps picking', (` | deleted widget test |
| `test/ui/pages/home/library_box_select_test.dart` | 201 | widget test | `testWidgets('a box picks what it touches — never the folder — and a new '` | deleted widget test |
| `test/ui/pages/home/library_drag_selection_test.dart` | 176 | widget test | `testWidgets('holding a picked card drags every pick onto a folder tile, '` | deleted widget test |
| `test/ui/pages/home/library_folder_order_test.dart` | 141 | widget test | `testWidgets('Name (A→Z) puts folders and group chats in name order', (` | deleted widget test |
| `test/ui/pages/home/library_gesture_harness.dart` | 167 | widget test | `(no assertion line)` | deleted widget test |
| `test/ui/pages/home/library_import_picker_failure_test.dart` | 187 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/pages/home/library_select_all_test.dart` | 269 | widget test | `testWidgets('Select all takes only what the search found, at this level', (` | deleted widget test |
| `test/ui/pages/home/library_selecting_toolbar_test.dart` | 88 | widget test | `testWidgets('picking at $width px: no overflow, the header stays whole', (` | deleted widget test |
| `test/ui/pages/home/library_selection_hidden_test.dart` | 123 | widget test | `testWidgets('a pick the search hides is counted as hidden, not lost', (` | deleted widget test |
| `test/ui/pages/home/library_selection_test.dart` | 110 | widget test | `test('a click toggles one card; the last pick out ends the mode', () {` | deleted widget test |
| `test/ui/pages/home/manage_chats_new_chat_test.dart` | 50 | widget test | `testWidgets('Start New Chat is offered with $count saved chat(s)', (` | deleted widget test |
| `test/ui/pages/home/no_portrait_placeholder_test.dart` | 193 | widget test | `testWidgets('a cold card never paints the flat colour first', (tester) async {` | deleted widget test |
| `test/ui/pages/home/open_chat_env_test.dart` | 46 | widget test | `test('OPEN_CHAT omit/default is a no-op', () {` | deleted widget test |
| `test/ui/pages/home/open_section_env_test.dart` | 54 | widget test | `test('OPEN_SECTION omit/default is a no-op', () {` | deleted widget test |
| `test/ui/pages/import_destination_step_test.dart` | 77 | widget test | `testWidgets('group and chat options only appear when available',` | deleted widget test |
| `test/ui/pages/import_lorebook_world_name_gate_test.dart` | 78 | widget test | `testWidgets('clearing the World name disables Import; a name re-enables it', (` | deleted widget test |
| `test/ui/pages/manual_creator_boons_choice_test.dart` | 19 | widget test | `test('an explicit off on the manual creator is what the card stores', () {` | deleted widget test |
| `test/ui/pages/model_manager_scroll_test.dart` | 102 | widget test | `testWidgets('collapsed result cards build no quant rows', (tester) async {` | deleted widget test |
| `test/ui/pages/needs_off_reenable_save_test.dart` | 97 | widget test | `testWidgets('turning Hunger and Bladder back on then Save does not throw', (` | deleted widget test |
| `test/ui/pages/persona_import_accent_test.dart` | 25 | widget test | `testWidgets('empty-state Import JSON icon is porch amber, not cyan', (` | deleted widget test |
| `test/ui/pages/persona_world_unsaved_test.dart` | 109 | widget test | `testWidgets('closes quietly when nothing was typed', (tester) async {` | deleted widget test |
| `test/ui/pages/repository_auth_password_hint_test.dart` | 27 | widget test | `testWidgets('the empty password box says what to type, not dots', (` | deleted widget test |
| `test/ui/pages/repository/stoop_art_head_safe_test.dart` | 136 | widget test | `testWidgets('character tile: square box, art anchored to the top', (` | deleted widget test |
| `test/ui/pages/repository/stoop_card_comments_test.dart` | 753 | widget test | `testWidgets("1. guest: Sign in to comment, no TextField / Post", (` | deleted widget test |
| `test/ui/pages/repository/stoop_description_parity_test.dart` | 127 | widget test | `testWidgets('grid tile keeps two summary lines and does not clip mid-word', (` | deleted widget test |
| `test/ui/pages/repository/stoop_detail_untrusted_json_test.dart` | 35 | widget test | `).readAsStringSync();` | deleted widget test |
| `test/ui/pages/repository/stoop_list_climate_regression_test.dart` | 106 | widget test | `testWidgets('a lore-only list row shows WORLD and LORE, not CLIMATE', (` | deleted widget test |
| `test/ui/pages/repository/stoop_notifications_tab_test.dart` | 31 | widget test | `testWidgets('SYSTEM notice body is visible', (tester) async {` | deleted widget test |
| `test/ui/pages/repository/stoop_nsfw_refresh_test.dart` | 167 | widget test | `testWidgets('toggling Show NSFW content reloads the live browse grid', (` | deleted widget test |
| `test/ui/pages/repository/stoop_report_test.dart` | 61 | widget test | `testWidgets('unverified users never get the Report button', (tester) async {` | deleted widget test |
| `test/ui/pages/repository/stoop_upload_comments_switch_test.dart` | 78 | widget test | `testWidgets("Content step: Adult switch, then Comments switch, default OFF", (` | deleted widget test |
| `test/ui/pages/repository/stoop_upload_content_step_test.dart` | 192 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/pages/repository/stoop_verified_badge_test.dart` | 95 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/pages/repository/stoop_world_climate_badge_test.dart` | 114 | widget test | `testWidgets('WORLD tile with climate_enabled true shows WORLD+CLIMATE', (` | deleted widget test |
| `test/ui/pages/repository/stoop_world_share_note_test.dart` | 48 | widget test | `test('a leaf place names the root it rides and counts the branch', () {` | deleted widget test |
| `test/ui/pages/settings_page_helpers_test.dart` | 35 | widget test | `test('oMLX fetches from its own fixed local server, never the remote', () {` | deleted widget test |
| `test/ui/pages/settings_page_launch_state_test.dart` | 47 | widget test | `final page = File('lib/ui/pages/settings_page.dart').readAsStringSync();` | deleted widget test |
| `test/ui/pages/starter_worlds_dialog_test.dart` | 163 | widget test | `testWidgets('opens from the Worlds header, lists seven, and a double '` | deleted widget test |
| `test/ui/pages/story_page_helpers_test.dart` | 42 | widget test | `test('counts the [EVENT N] markers the distiller writes', () {` | deleted widget test |
| `test/ui/pages/story_reader_page_interaction_test.dart` | 205 | widget test | `testWidgets('reader page-turn chevrons and TOC drawer actually work', (` | deleted widget test |
| `test/ui/pages/story_setup_double_tap_test.dart` | 216 | widget test | `testWidgets('a double tap on Next advances exactly one step', (tester) async {` | deleted widget test |
| `test/ui/pages/story_setup_unsaved_test.dart` | 159 | widget test | `testWidgets('back from an empty new story leaves quietly', (tester) async {` | deleted widget test |
| `test/ui/pages/story_structure_disabled_tap_test.dart` | 70 | widget test | `testWidgets('a press on the greyed Generate act leaves the act open', (` | deleted widget test |
| `test/ui/pages/styled_text_controller_api_test.dart` | 685 | widget test | `testWidgets('accepts the standard parameters', (tester) async {` | deleted widget test |
| `test/ui/pages/world_blank_name_test.dart` | 363 | widget test | `testWidgets('Create World with a blank name saves nothing and says why', (` | deleted widget test |
| `test/ui/pages/world_create_dialog_footer_test.dart` | 158 | widget test | `testWidgets('Create World climate ON at rest — footer clear ($tag)', (` | deleted widget test |
| `test/ui/pages/world_lore_from_character_test.dart` | 258 | widget test | `testWidgets('the picker returns only the ticked entries', (tester) async {` | deleted widget test |
| `test/ui/pages/world_management/world_ambience_library_test.dart` | 104 | widget test | `testWidgets('the library lists stored sounds inline, no dialog route', (` | deleted widget test |
| `test/ui/pages/world_management/world_ambience_picker_test.dart` | 89 | widget test | `testWidgets('the ambience flow asks for the audio category and MP3 only', (` | deleted widget test |
| `test/ui/pages/worlds/season_start_picker_test.dart` | 37 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/primary_portrait_refresh_test.dart` | 101 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/advanced_tab_duplicates_test.dart` | 35 | widget test | `testWidgets('Advanced has no Hardware & GPU copy and no KV cache; '` | deleted widget test |
| `test/ui/settings/after_dark_group_test.dart` | 592 | widget test | `testWidgets('with 18+ off, the adult group is absent — not merely dimmed', (` | deleted widget test |
| `test/ui/settings/appearance_chat_capsule_test.dart` | 128 | widget test | `testWidgets('ChatCapsulePreview renders two-turn exchange with real renderer', (` | deleted widget test |
| `test/ui/settings/appearance_mood_gates_test.dart` | 138 | widget test | `testWidgets('Background weather goes away with Story Weather off', (` | deleted widget test |
| `test/ui/settings/backend_tab_engine_recheck_test.dart` | 84 | widget test | `testWidgets('opening the Backend tab after the engine file is removed '` | deleted widget test |
| `test/ui/settings/backend_tab_order_test.dart` | 126 | widget test | `testWidgets('H0 chat stack is contiguous before Side jobs', (tester) async {` | deleted widget test |
| `test/ui/settings/call_system_prompt_field_test.dart` | 88 | widget test | `testWidgets('typing keeps one live field — focus and caret survive', (` | deleted widget test |
| `test/ui/settings/chaos_global_toggle_test.dart` | 121 | widget test | `testWidgets('Chaos Mode is a row on the tab and it works alone', (` | deleted widget test |
| `test/ui/settings/color_picker_dialog_test.dart` | 71 | widget test | `testWidgets('Select Color opens in the warm-porch dialog', (tester) async {` | deleted widget test |
| `test/ui/settings/color_row_test.dart` | 44 | widget test | `testWidgets('a wide pane keeps the swatch at its right edge', (tester) async {` | deleted widget test |
| `test/ui/settings/context_floor_warning_test.dart` | 92 | widget test | `testWidgets('the Generation tab warns about a 2,048 context, and about a '` | deleted widget test |
| `test/ui/settings/flash_attention_compressed_note_test.dart` | 87 | widget test | `testWidgets('switched off with an 8-bit cache, the switch says the cache '` | deleted widget test |
| `test/ui/settings/general_app_system_section_test.dart` | 40 | widget test | `testWidgets('AppSystemSection renders updates, spellcheck, 18+ themes, and Porch Life signpost', (tester) async {` | deleted widget test |
| `test/ui/settings/general_chat_behavior_section_test.dart` | 34 | widget test | `testWidgets('ChatBehaviorSection renders message side and streaming toggles', (tester) async {` | deleted widget test |
| `test/ui/settings/general_prompts_section_test.dart` | 112 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/general_tab_preset_chip_test.dart` | 94 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/general_tab_saved_prompt_label_test.dart` | 246 | widget test | `testWidgets('a preset button clears the stale saved-prompt name', (` | deleted widget test |
| `test/ui/settings/generation_preset_bar_test.dart` | 137 | widget test | `testWidgets('Save as new writes once, then edits and a load show on the '` | deleted widget test |
| `test/ui/settings/generation_value_reset_test.dart` | 79 | widget test | `testWidgets('↺ shows only while the value differs, and resets to the '` | deleted widget test |
| `test/ui/settings/hf_token_section_test.dart` | 51 | widget test | `testWidgets('a double-clicked Save writes the token once and does not '` | deleted widget test |
| `test/ui/settings/kobold_idle_unload_row_test.dart` | 51 | widget test | `testWidgets('starts on Off; a tapped time is chosen and kept', (` | deleted widget test |
| `test/ui/settings/kobold_keep_recent_row_test.dart` | 54 | widget test | `testWidgets('starts on Off; a tapped count is chosen and kept', (` | deleted widget test |
| `test/ui/settings/kobold_speed_test_overlay_test.dart` | 202 | widget test | `testWidgets('asked first, then followed step by step, then one line; '` | deleted widget test |
| `test/ui/settings/kobold_status_card_backend_test.dart` | 106 | widget test | `testWidgets('choosing "CPU only" in Settings changes what the card says, '` | deleted widget test |
| `test/ui/settings/kobold_status_card_ceiling_test.dart` | 115 | widget test | `testWidgets('an 8k model: 8,192 and the size in use, and a plain warning', (` | deleted widget test |
| `test/ui/settings/kobold_status_card_leave_test.dart` | 111 | widget test | `testWidgets('leaving the page before the wait is over still loads the new '` | deleted widget test |
| `test/ui/settings/kobold_status_card_manual_layers_test.dart` | 99 | widget test | `testWidgets('switching "Set layers myself" on and off changes what the '` | deleted widget test |
| `test/ui/settings/kobold_status_card_speed_test_test.dart` | 168 | widget test | `testWidgets('the button sits under the context, with no settings named', (` | deleted widget test |
| `test/ui/settings/kobold_status_card_stop_reason_test.dart` | 95 | widget test | `testWidgets('stopped on its own: the card says why, under the header', (` | deleted widget test |
| `test/ui/settings/kobold_status_card_swa_test.dart` | 132 | widget test | `testWidgets('a preset that says nothing about sliding window, on a model '` | deleted widget test |
| `test/ui/settings/kobold_status_card_test.dart` | 194 | widget test | `testWidgets('it says how the model runs here in plain words, no machinery', (` | deleted widget test |
| `test/ui/settings/kobold_status_card_unreadable_test.dart` | 103 | widget test | `testWidgets('a model file that is gone: reading, then could not be read', (` | deleted widget test |
| `test/ui/settings/launch_options_other_backend_test.dart` | 70 | widget test | `testWidgets('chat on a Custom server: the options say they do not apply', (` | deleted widget test |
| `test/ui/settings/mcp_porch_life_test.dart` | 56 | widget test | `testWidgets('Porch Life shows Web Search and the tools folder, not MCP', (` | deleted widget test |
| `test/ui/settings/objectives_toggle_test.dart` | 168 | widget test | `testWidgets('Objectives has a switch at last, and it is live', (` | deleted widget test |
| `test/ui/settings/opencode_auto_check_test.dart` | 89 | widget test | `testWidgets('settings mount does not hit GitHub when auto-check is off', (` | deleted widget test |
| `test/ui/settings/planner_toggle_test.dart` | 76 | widget test | `testWidgets('Planner row exists, default off', (tester) async {` | deleted widget test |
| `test/ui/settings/porch_life_defaults_only_test.dart` | 74 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/porch_life_fahrenheit_gate_test.dart` | 95 | widget test | `testWidgets('°F greys out with the clock off, and comes back with it', (` | deleted widget test |
| `test/ui/settings/porch_life_refactor_test.dart` | 164 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/porch_life_tab_interaction_test.dart` | 283 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/preset_owns_context_test.dart` | 176 | widget test | `testWidgets('KoboldCpp with a preset: locked, and says why', (` | deleted widget test |
| `test/ui/settings/remote_provider_bar_test.dart` | 39 | widget test | `testWidgets('one row of hosts; oMLX omitted unless showOmlx', (tester) async {` | deleted widget test |
| `test/ui/settings/sampler_knobs_test.dart` | 212 | widget test | `testWidgets(host, (tester) async {` | deleted widget test |
| `test/ui/settings/scene_sound_controls_test.dart` | 141 | widget test | `testWidgets('the volume moves only with Scene sound on', (tester) async {` | deleted widget test |
| `test/ui/settings/settings_amd_acceleration_test.dart` | 64 | widget test | `testWidgets('the first visit saves no acceleration choice and says nothing', (` | deleted widget test |
| `test/ui/settings/settings_browse_preset_reloads_test.dart` | 60 | widget test | `testWidgets('a preset chosen with Browse goes into the running KoboldCpp, '` | deleted widget test |
| `test/ui/settings/settings_dropdown_follows_kept_reload_test.dart` | 66 | widget test | `testWidgets('a model that was not loaded is not the one the dropdown '` | deleted widget test |
| `test/ui/settings/settings_first_visit_saves_nothing_test.dart` | 59 | widget test | `testWidgets('on $label the first visit saves nothing and says nothing', (` | deleted widget test |
| `test/ui/settings/settings_group_card_test.dart` | 61 | widget test | `testWidgets('SettingsGroupCard renders children with hairline dividers', (tester) async {` | deleted widget test |
| `test/ui/settings/settings_model_dropdown_last_used_test.dart` | 85 | widget test | `testWidgets('the dropdown opens on the last-used model, and Start loads '` | deleted widget test |
| `test/ui/settings/settings_model_list_rescans_test.dart` | 167 | widget test | `testWidgets('a model copied into the folder while the app runs is listed '` | deleted widget test |
| `test/ui/settings/settings_preset_kept_for_its_model_test.dart` | 181 | widget test | `testWidgets('picked from the list is kept for B, and picking A later '` | deleted widget test |
| `test/ui/settings/settings_reload_refused_test.dart` | 97 | widget test | `testWidgets('a model KoboldCpp could not load: the page says why in a '` | deleted widget test |
| `test/ui/settings/settings_start_keeps_saved_launch_settings_test.dart` | 122 | widget test | `testWidgets('a context chosen on the Local model card survives Start', (` | deleted widget test |
| `test/ui/settings/settings_tab_focus_ink_test.dart` | 101 | widget test | `testWidgets('a picked dropdown scrolled up keeps its focus box inside the '` | deleted widget test |
| `test/ui/settings/side_jobs_section_test.dart` | 208 | widget test | `testWidgets('H2 Same as chat hides extras', (tester) async {` | deleted widget test |
| `test/ui/settings/standalone_clock_opt_in_test.dart` | 73 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/studio_slider_card_test.dart` | 164 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/studio_slider_track_shape_test.dart` | 126 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/settings/super_grok_backend_test.dart` | 100 | widget test | `testWidgets('signed out: sign-in shows, the key box waits to be asked', (` | deleted widget test |
| `test/ui/settings/thinking_mode_unread_test.dart` | 218 | widget test | `testWidgets('a Custom server without the model route settles on '` | deleted widget test |
| `test/ui/settings/thinking_off_level_test.dart` | 114 | widget test | `testWidgets('picking a level while off turns thinking on first', (` | deleted widget test |
| `test/ui/settings/thinking_strength_control_test.dart` | 86 | widget test | `testWidgets(':thinking model shows High and Max, not Low or Medium',` | deleted widget test |
| `test/ui/settings/voice_media_tab_interaction_test.dart` | 241 | widget test | `testWidgets('every section of the Voice & Media tab renders and takes taps', (` | deleted widget test |
| `test/ui/settings/web_login_section_updates_test.dart` | 113 | widget test | `testWidgets('a login made from the phone shows without reopening, and a '` | deleted widget test |
| `test/ui/settings/web_search_global_toggle_test.dart` | 69 | widget test | `testWidgets('Web Search is a row on Porch Life and defaults off', (` | deleted widget test |
| `test/ui/settings/web_search_key_field_test.dart` | 84 | widget test | `testWidgets('key writes only on Save and Remove clears it', (tester) async {` | deleted widget test |
| `test/ui/settings/wiki_url_field_test.dart` | 71 | widget test | `testWidgets('Porch Life shows the wiki URL box (ensureVisible)', (` | deleted widget test |
| `test/ui/settings/wiki_url_list_test.dart` | 54 | widget test | `testWidgets('Save adds a host; remove deletes it', (tester) async {` | deleted widget test |
| `test/ui/settings/worker_backend_kobold_section_test.dart` | 54 | widget test | `testWidgets('Kobold worker slot shows a dedicated GGUF picker', (` | deleted widget test |
| `test/ui/settings/worker_backend_section_test.dart` | 41 | widget test | `testWidgets('dual-local banner names the GPU fight', (tester) async {` | deleted widget test |
| `test/ui/settings/worker_kobold_kcpps_picker_test.dart` | 75 | widget test | `testWidgets('same GGUF inherits the chat-speech .kcpps', (tester) async {` | deleted widget test |
| `test/ui/settings/worker_kobold_model_picker_test.dart` | 47 | widget test | `testWidgets('empty worker path says same as Models tab', (tester) async {` | deleted widget test |
| `test/ui/stoop_adult_lock_test.dart` | 491 | widget test | `testWidgets('a forced tick is WITHDRAWN when a clean card is picked next', (` | deleted widget test |
| `test/ui/stoop_birthday_section_test.dart` | 152 | widget test | `testWidgets('opens on a valid birthday so the date is visible', (t) async {` | deleted widget test |
| `test/ui/stoop_wardrobe_section_test.dart` | 152 | widget test | `testWidgets('renders both lists with a total count', (t) async {` | deleted widget test |
| `test/ui/story_setup/story_setup_from_world_test.dart` | 203 | widget test | `testWidgets('New Story from a world opens on Idea with the world picked', (` | deleted widget test |
| `test/ui/story_setup/story_shape_summary_test.dart` | 28 | widget test | `test('a novel is named once, by its length', () {` | deleted widget test |
| `test/ui/story_setup/story_world_card_test.dart` | 322 | widget test | `testWidgets('picking a world starts the story at its starred place', (` | deleted widget test |
| `test/ui/story_studio/lore_world_card_test.dart` | 316 | widget test | `testWidgets('the Lore tab names the world and chips the copied entries', (` | deleted widget test |
| `test/ui/tab_body_ink_host_test.dart` | 128 | widget test | `testWidgets('Model Manager tabs keep their ink off the tab bar', (` | deleted widget test |
| `test/ui/theme/app_palette_test.dart` | 417 | widget test | `testWidgets('Porch paints exactly the pre-theme colors ($b)', (t) async {` | deleted widget test |
| `test/ui/theme/app_themes_test.dart` | 177 | widget test | `test('${theme.label} reads in both modes', () {` | deleted widget test |
| `test/ui/theme/ink_on_fill_test.dart` | 26 | widget test | `test('ink on $name reads at 4.5:1 or better', () {` | deleted widget test |
| `test/ui/theme/realism_colors_mood_test.dart` | 109 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/theme/web_theme_tokens_test.dart` | 219 | widget test | `testWidgets('tokens that copy a desktop helper match it', (t) async {` | deleted widget test |
| `test/ui/waifu/waifu_ask_dialog_test.dart` | 67 | widget test | `testWidgets('names her and shows the full command', (tester) async {` | deleted widget test |
| `test/ui/waifu/waifu_busy_states_test.dart` | 141 | widget test | `testWidgets('resume shows the card opening and reports a failed load', (` | deleted widget test |
| `test/ui/waifu/waifu_chrome_once_test.dart` | 133 | widget test | `testWidgets('Plan/Build/Yolo chips live only on the sidebar ModeBar', (` | deleted widget test |
| `test/ui/waifu/waifu_composer_enter_test.dart` | 79 | widget test | `testWidgets('Enter in the box sends the task', (tester) async {` | deleted widget test |
| `test/ui/waifu/waifu_home_toggle_test.dart` | 52 | widget test | `testWidgets('Waifu Coder is a sibling of Chats and Porch Stories', (` | deleted widget test |
| `test/ui/waifu/waifu_session_a11y_test.dart` | 93 | widget test | `testWidgets('a failed tool reads as a cross and says failed', (tester) async {` | deleted widget test |
| `test/ui/waifu/waifu_sit_saves_test.dart` | 207 | widget test | `testWidgets('sitting down parks the folder before any chat turn', (` | deleted widget test |
| `test/ui/waifu/waifu_stage_lines_test.dart` | 51 | widget test | `testWidgets('a stage row is centred narration, not a bubble', (tester) async {` | deleted widget test |
| `test/ui/waifu/waifu_thought_collapsed_test.dart` | 70 | widget test | `testWidgets('Waifu Thought stays folded until the chevron, then closes', (` | deleted widget test |
| `test/ui/waifu/waifu_tool_log_below_test.dart` | 33 | widget test | `testWidgets('tool actions sit below the bubble, not above Thought', (` | deleted widget test |
| `test/ui/waifu/waifu_wizard_hidden_test.dart` | 34 | widget test | `testWidgets('folder picker hides dot dirs until Show hidden', (tester) async {` | deleted widget test |
| `test/ui/waifu/waifu_wizard_test.dart` | 131 | widget test | `testWidgets('wizard chrome is Project → Coworker → Start', (tester) async {` | deleted widget test |
| `test/ui/waifu/waifu_wizard_ux_test.dart` | 136 | widget test | `testWidgets('Use this folder moves on in one tap; Back works on every '` | deleted widget test |
| `test/ui/widgets/app_text_field_spellcheck_menu_test.dart` | 131 | widget test | `testWidgets('a suggestion still on the live text is applied', (tester) async {` | deleted widget test |
| `test/ui/widgets/call_overlay_lifecycle_test.dart` | 196 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/widgets/chance_time_overlay_wheel_test.dart` | 147 | widget test | `testWidgets('SPIN decides the slot first and the wheel lands on it; the '` | deleted widget test |
| `test/ui/widgets/character_stats_section_test.dart` | 167 | widget test | `testWidgets('shows the counts for a character you have chatted with', (` | deleted widget test |
| `test/ui/widgets/character_voice_picker_test.dart` | 113 | widget test | `testWidgets('with no assigned voice, the global option names the global '` | deleted widget test |
| `test/ui/widgets/current_task_retired_test.dart` | 105 | widget test | `testWidgets('the character editor no longer offers a Current Task box', (` | deleted widget test |
| `test/ui/widgets/db_init_error_app_test.dart` | 48 | widget test | `testWidgets('default variant blames the database', (tester) async {` | deleted widget test |
| `test/ui/widgets/download_queue_panel_test.dart` | 89 | widget test | `testWidgets('light-mode status lines clear 4.5:1 on the surface and card', (` | deleted widget test |
| `test/ui/widgets/expanded_editor_dialog_test.dart` | 118 | widget test | `testWidgets('opens dialog with correct title', (tester) async {` | deleted widget test |
| `test/ui/widgets/folder_character_picker_test.dart` | 163 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/widgets/folder_drag_drop_test.dart` | 154 | widget test | `testWidgets('a group cast drags onto a folder (was impossible)', (` | deleted widget test |
| `test/ui/widgets/gen_preset_notice_toast_test.dart` | 46 | widget test | `testWidgets('a model switch toasts once and Undo restores the values', (` | deleted widget test |
| `test/ui/widgets/gpu_layers_field_test.dart` | 59 | widget test | `testWidgets('Automatic shows no layer box and, with nothing to say, no '` | deleted widget test |
| `test/ui/widgets/graphics_memory_unknown_test.dart` | 106 | widget test | `testWidgets('My Models says the fit is unknown, not 0%', (tester) async {` | deleted widget test |
| `test/ui/widgets/greeting_seed_form_test.dart` | 376 | widget test | `testWidgets('empty overlay {} looks inherit (mild) and sliders are unset', (` | deleted widget test |
| `test/ui/widgets/greeting_seed_needs_visible_test.dart` | 45 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/widgets/group_alternate_greetings_editor_test.dart` | 37 | widget test | `testWidgets(` | deleted widget test |
| `test/ui/widgets/group_member_card_overflow_test.dart` | 119 | widget test | `testWidgets('soft + NEXT header does not overflow at sidebar widths', (` | deleted widget test |
| `test/ui/widgets/group_setting_picker_test.dart` | 162 | widget test | `testWidgets('$name ${brightness.name}: the picked world wears the '` | deleted widget test |
| `test/ui/widgets/guarded_picker_test.dart` | 103 | widget test | `testWidgets('a save window that fails says so, and Try again reopens it', (` | deleted widget test |
| `test/ui/widgets/hf_quant_row_test.dart` | 157 | widget test | `testWidgets('oversize file keeps the download button tappable and '` | deleted widget test |
| `test/ui/widgets/kcpps_chat_template_field_test.dart` | 146 | widget test | `testWidgets('choose and clear the template with restart guidance', (` | deleted widget test |
| `test/ui/widgets/kcpps_model_status_test.dart` | 103 | widget test | `testWidgets('names the model file the preset points at', (tester) async {` | deleted widget test |
| `test/ui/widgets/kobold_home_status_test.dart` | 106 | widget test | `testWidgets('chat on KoboldCpp: why it stopped is said', (tester) async {` | deleted widget test |
| `test/ui/widgets/kobold_status_bar_test.dart` | 53 | widget test | `testWidgets('stopped with why: the words, and nothing moving', (` | deleted widget test |
| `test/ui/widgets/library_view_scope_test.dart` | 126 | widget test | `test('Everywhere finds cards and groups in every folder', () {` | deleted widget test |
| `test/ui/widgets/milestone_card_test.dart` | 199 | widget test | `testWidgets('shows the approved words: title, kind, ring, receipt', (` | deleted widget test |
| `test/ui/widgets/missing_avatar_fallback_test.dart` | 39 | widget test | `testWidgets('group member card with a missing avatar file shows a letter', (` | deleted widget test |
| `test/ui/widgets/needs_band_colours_test.dart` | 77 | widget test | `testWidgets('NeedsBar${mini ? ' (mini)' : ''} bands, $name', (` | deleted widget test |
| `test/ui/widgets/needs_clock_off_note_test.dart` | 158 | widget test | `testWidgets('Porch Life: switching Passage of Time off shows the line on '` | deleted widget test |
| `test/ui/widgets/placeholder_portrait_everywhere_test.dart` | 323 | widget test | `testWidgets('folder and group mosaics show the person icon, not the box', (` | deleted widget test |
| `test/ui/widgets/plan_lines_identity_test.dart` | 85 | widget test | `testWidgets('plan-lines editor is omitted when the flag is off', (tester) async {` | deleted widget test |
| `test/ui/widgets/realism_form_caret_test.dart` | 127 | widget test | `testWidgets('SyncedTextField keeps the caret through a parent rebuild', (` | deleted widget test |
| `test/ui/widgets/realism_form_edit_scroll_test.dart` | 86 | widget test | `testWidgets('edit scroll parks Relationship gap below the Details tab', (` | deleted widget test |
| `test/ui/widgets/realism_form_porch_life_ungated_test.dart` | 73 | widget test | `testWidgets('Porch Life chips stay up with the Realism Engine off', (` | deleted widget test |
| `test/ui/widgets/realism_form_relationship_padding_test.dart` | 88 | widget test | `testWidgets('Relationship header has 20px above it when Needs is present', (` | deleted widget test |
| `test/ui/widgets/realism_verification_sliders_test.dart` | 101 | widget test | `testWidgets('verification sliders wait while Verification is off', (` | deleted widget test |
| `test/ui/widgets/recovery_slider_hidden_for_none_test.dart` | 185 | widget test | `testWidgets('None / multiorgasmic hides the minutes slider and the '` | deleted widget test |
| `test/ui/widgets/sidebar_reading_size_test.dart` | 108 | widget test | `testWidgets('ordinary sizes keep the 250 px sidebar', (tester) async {` | deleted widget test |
| `test/ui/widgets/sidebar_version_copy_test.dart` | 71 | widget test | `testWidgets('tapping the version copies it and confirms', (tester) async {` | deleted widget test |
| `test/ui/widgets/today_line_test.dart` | 67 | widget test | `testWidgets('Plans + line shows the sentence under TimeStrip', (` | deleted widget test |
| `test/ui/widgets/trait_kit_editor_test.dart` | 318 | widget test | `testWidgets('Add appends an unpinned empty boon and the counter is honest', (` | deleted widget test |
| `test/ui/widgets/unsaved_changes_guard_test.dart` | 204 | widget test | `testWidgets('back from a clean page leaves without asking', (tester) async {` | deleted widget test |
| `test/ui/widgets/vision_check_again_test.dart` | 124 | widget test | `testWidgets('"Check again" turns a firm "none" into "supported" once the '` | deleted widget test |
| `test/ui/widgets/wardrobe_editor_test.dart` | 122 | widget test | `testWidgets('both pairs present renders Wearing and Carrying', (t) async {` | deleted widget test |
| `test/ui/widgets/wardrobe_enable_toggle_test.dart` | 154 | widget test | `testWidgets('enable switch is inside the wardrobe card', (t) async {` | deleted widget test |
| `test/ui/widgets/warm_dialog_confirm_ink_test.dart` | 86 | widget test | `testWidgets('dark mode amber gets dark ink', (tester) async {` | deleted widget test |
| `test/ui/widgets/work_identity_card_test.dart` | 96 | widget test | `testWidgets('Work uses Ambitions chrome, not a grey WORK stub', (` | deleted widget test |
| `test/ui/widgets/work_row_test.dart` | 156 | widget test | `testWidgets('Occupation title binds the real WorkRow field', (tester) async {` | deleted widget test |
| `test/ui/window_chrome_test.dart` | 84 | widget test | `test('macOS window chrome is an opaque native title bar', () {` | deleted widget test |
| `test/ui/window_size_env_test.dart` | 39 | widget test | `test('WINDOW_WIDTH/HEIGHT omit/0 is unset', () {` | deleted widget test |
| `test/ui/worlds/world_library_rows_test.dart` | 262 | widget test | `test('all: roots with children become sections; childless + dangling go '` | deleted widget test |
| `test/ui/worlds/world_place_card_story_test.dart` | 87 | widget test | `testWidgets('the world card\'s menu offers Write a story here when wired', (` | deleted widget test |
| `test/ui/worlds/world_place_card_test.dart` | 234 | widget test | `testWidgets('tap opens the editor even when selection is armed', (` | deleted widget test |
| `test/ui/worlds/world_starting_place_test.dart` | 187 | widget test | `testWidgets('starring a place names it on the world card; starring another '` | deleted widget test |
| `web_ui/src/api/client.error.test.ts` | 23 | widget test | `it('prefers the JSON error field over the raw body', () => {` | component render test |
| `web_ui/src/api/client.timeout.test.ts` | 23 | widget test | `it('rejects with a timeout the caller can tell apart', async () => {` | component render test |
| `web_ui/src/api/ws.test.ts` | 73 | widget test | `it('does not close a socket that is still connecting; it closes once it opens', () => {` | component render test |
| `web_ui/src/chatColors.test.ts` | 33 | widget test | `it('returns the defaults when nothing is saved', () => {` | component render test |
| `web_ui/src/components/AccentPickerSettings.test.tsx` | 92 | widget test | `root.render(createElement(AccentPickerSettings));` | component render test |
| `web_ui/src/components/aichargen/AvatarRail.test.tsx` | 189 | widget test | `async function render() {` | component render test |
| `web_ui/src/components/aichargen/chargenForm.voice.test.ts` | 24 | widget test | `it('defaults to first-person present and forwards sex on Quick', () => {` | component render test |
| `web_ui/src/components/aichargen/enhanceForm.recipe.test.ts` | 27 | widget test | `it('sends the recipe Enhance wrote with when its greetings are taken', () => {` | component render test |
| `web_ui/src/components/aichargen/enhanceForm.voice.test.ts` | 23 | widget test | `it('omits voice keys when the client did not pass them', () => {` | component render test |
| `web_ui/src/components/aichargen/GreetingsStep.profile.test.tsx` | 147 | widget test | `root.render(createElement(GreetingsStep, { characterId: '7', onWritingChange: (w: boolean) => busy.push(w) }));` | component render test |
| `web_ui/src/components/aichargen/GreetingsStep.test.tsx` | 157 | widget test | `root.render(createElement(GreetingsStep, { characterId: '7', onWritingChange: (w: boolean) => busy.push(w) }));` | component render test |
| `web_ui/src/components/aichargen/InterviewCard.test.tsx` | 357 | widget test | `async function render(width: number, over: Partial<ChargenForm> = {}) {` | component render test |
| `web_ui/src/components/aichargen/ProfileStep.test.tsx` | 309 | widget test | `function render(view: ProfileView \| null, characterId?: string) {` | component render test |
| `web_ui/src/components/aichargen/RealismStep.test.tsx` | 223 | widget test | `root.render(createElement(RealismStep, { ref, characterId: 'c1', onWritingChange }));` | component render test |
| `web_ui/src/components/aichargen/ReviewStep.test.tsx` | 243 | widget test | `async function render() {` | component render test |
| `web_ui/src/components/aichargen/TemplatePicker.test.tsx` | 285 | widget test | `async function render(width: number, over: { templates?: CreatorTemplate[] \| null; error?: string; selected?: string \| n` | component render test |
| `web_ui/src/components/aichargen/TemplateSheets.test.tsx` | 223 | widget test | `await act$(() => root.render(createElement(TemplateSaveBar, { form: FORM, templates: LIST, startedFrom, onSaved })));` | component render test |
| `web_ui/src/components/AppearanceControls.test.tsx` | 150 | widget test | `root.render(createElement(UiFontSettings));` | component render test |
| `web_ui/src/components/AppErrorBoundary.test.tsx` | 54 | widget test | `root.render(` | component render test |
| `web_ui/src/components/BackgroundWeatherSettings.ambient.test.tsx` | 97 | widget test | `root.render(createElement(BackgroundWeatherSettings));` | component render test |
| `web_ui/src/components/BackgroundWeatherSettings.effects.test.tsx` | 94 | widget test | `root.render(createElement(BackgroundWeatherSettings));` | component render test |
| `web_ui/src/components/BackgroundWeatherSettings.sound.test.tsx` | 121 | widget test | `root.render(createElement(BackgroundWeatherSettings));` | component render test |
| `web_ui/src/components/BogeyLinkLine.test.tsx` | 135 | widget test | `root.render(` | component render test |
| `web_ui/src/components/BubbleOpacitySettings.test.tsx` | 101 | widget test | `root.render(createElement(BubbleOpacitySettings));` | component render test |
| `web_ui/src/components/ChanceTimeModal.wheel.test.tsx` | 121 | widget test | `function render(props: Partial<Parameters<typeof ChanceTimeModal>[0]> = {}) {` | component render test |
| `web_ui/src/components/CharacterPicker.placeholder.test.tsx` | 40 | widget test | `root.render(createElement(CharacterPicker, { onPick: () => {}, onClose: () => {} }));` | component render test |
| `web_ui/src/components/CharacterPicker.scope.test.tsx` | 40 | widget test | `root.render(createElement(CharacterPicker, { onPick: () => {}, onClose: () => {} }));` | component render test |
| `web_ui/src/components/CharacterStatsCard.test.tsx` | 69 | widget test | `act(() => root.render(createElement(CharacterStatsCard, { characterId })));` | component render test |
| `web_ui/src/components/ChatColorsSettings.preview.test.tsx` | 93 | widget test | `root.render(createElement(ChatColorsSettings));` | component render test |
| `web_ui/src/components/ChatColorsSettings.test.tsx` | 86 | widget test | `root.render(createElement(ChatColorsSettings));` | component render test |
| `web_ui/src/components/ChatComposer.autoSend.test.tsx` | 79 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatComposer.draft.test.tsx` | 120 | widget test | `function render(box: Box) {` | component render test |
| `web_ui/src/components/ChatComposer.hint.test.tsx` | 52 | widget test | `function render(apiReady: boolean, apiHint?: string \| null) {` | component render test |
| `web_ui/src/components/ChatComposer.ime.test.tsx` | 49 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatComposer.photo.test.tsx` | 49 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatComposer.test.tsx` | 109 | widget test | `function render(apiReady: boolean) {` | component render test |
| `web_ui/src/components/ChatInsight.groupLore.test.tsx` | 78 | widget test | `function render(groupLorebookUnreadable: boolean) {` | component render test |
| `web_ui/src/components/ChatInsight.memberRunning.test.tsx` | 88 | widget test | `function render(realism: Realism, extra: Record<string, unknown> = {}) {` | component render test |
| `web_ui/src/components/ChatInsight.mood.test.tsx` | 19 | widget test | `it('has no Mood row', () => {` | component render test |
| `web_ui/src/components/ChatInsight.moodRing.test.tsx` | 104 | widget test | `function render(realism: Realism, moodLook: MoodLook, moodPaints: MoodPaints \| null = paints) {` | component render test |
| `web_ui/src/components/ChatInsight.needBands.test.tsx` | 128 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatInsight.needs.test.tsx` | 20 | widget test | `it('renders Needs outside the realism-off paragraph', () => {` | component render test |
| `web_ui/src/components/ChatInsight.realismAllowed.test.tsx` | 78 | widget test | `function render(realism: Realism) {` | component render test |
| `web_ui/src/components/ChatInsight.reorder.test.tsx` | 217 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.cardLook.test.tsx` | 106 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.desktopRow.test.tsx` | 157 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.genStatus.test.tsx` | 131 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.impersonateStatus.test.tsx` | 68 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.memo.test.tsx` | 72 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.mood.test.tsx` | 78 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.numbers.test.tsx` | 109 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.openStick.test.tsx` | 237 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.repeatReply.test.tsx` | 66 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.revealHold.test.tsx` | 107 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChatMessageList.thinking.test.tsx` | 55 | widget test | `root.render(` | component render test |
| `web_ui/src/components/chatPackage.test.ts` | 36 | widget test | `it('keeps a simple name', () => {` | component render test |
| `web_ui/src/components/ChatPlacesSection.locations.test.tsx` | 153 | widget test | `root.render(createElement(ChatPlacesSection));` | component render test |
| `web_ui/src/components/ChatPlacesSection.startingPlace.test.tsx` | 106 | widget test | `root.render(createElement(ChatPlacesSection));` | component render test |
| `web_ui/src/components/chatSearch.test.tsx` | 41 | widget test | `it('an anchored pattern lights one hit, not the start of every run', () => {` | component render test |
| `web_ui/src/components/ChatSidebar.boonsBogies.test.tsx` | 210 | widget test | `async function render(onJumpToMessage?: (index: number) => void) {` | component render test |
| `web_ui/src/components/ChatSidebar.cards.test.tsx` | 258 | widget test | `async function render(isGroup: boolean) {` | component render test |
| `web_ui/src/components/ChatSidebar.gallery.test.tsx` | 145 | widget test | `async function render(isGroup: boolean) {` | component render test |
| `web_ui/src/components/ChatSidebar.groupDynamics.test.tsx` | 158 | widget test | `async function render(focusedId: string \| null) {` | component render test |
| `web_ui/src/components/ChatSidebar.groupState.test.tsx` | 172 | widget test | `async function render(realism: object, opts: { lite?: boolean } = {}) {` | component render test |
| `web_ui/src/components/ChatSidebar.memberSwitches.test.tsx` | 146 | widget test | `async function render(realism: object) {` | component render test |
| `web_ui/src/components/ChatSidebar.timeRule.test.tsx` | 132 | widget test | `async function render(realism: object, opts: { lite?: boolean } = {}) {` | component render test |
| `web_ui/src/components/ChatTools.clock.test.tsx` | 20 | widget test | `it('gates Earlier/Later and the calendar on clockRunning, not realism alone', () => {` | component render test |
| `web_ui/src/components/ChatTools.needs.test.tsx` | 78 | widget test | `root.render(createElement(ChatTools, { reloadKey: 0 }));` | component render test |
| `web_ui/src/components/ChatTools.oneShotMoved.test.tsx` | 69 | widget test | `root.render(createElement(ChatTools, { reloadKey: 0 }));` | component render test |
| `web_ui/src/components/ChatTools.realism.test.tsx` | 90 | widget test | `root.render(createElement(ChatTools, { reloadKey: 0 }));` | component render test |
| `web_ui/src/components/ChatTools.recap.test.tsx` | 122 | widget test | `function render(journalEnabled: boolean) {` | component render test |
| `web_ui/src/components/ChatTools.reorder.test.tsx` | 143 | widget test | `root.render(createElement(ChatTools, { reloadKey: 0 }));` | component render test |
| `web_ui/src/components/ChatToolsChaos.spin.test.tsx` | 93 | widget test | `function render(t: ToolsState) {` | component render test |
| `web_ui/src/components/ChatToolsMemory.bank.test.tsx` | 171 | widget test | `async function render(t: unknown, focusedId: string \| null = 'm1') {` | component render test |
| `web_ui/src/components/ChatToolsNsfw.refractory.test.tsx` | 158 | widget test | `function render(t: ToolsState) {` | component render test |
| `web_ui/src/components/ChatToolsPockets.toggle.test.tsx` | 133 | widget test | `root.render(` | component render test |
| `web_ui/src/components/chatToolsTextField.test.tsx` | 93 | widget test | `function render(value: string, onCommit: (v: string) => void) {` | component render test |
| `web_ui/src/components/ChipsRow.feelingsUnscored.test.tsx` | 45 | widget test | `function render(chips: Chips) {` | component render test |
| `web_ui/src/components/ChipsRow.feelingsUnscoredText.test.tsx` | 49 | widget test | `function render(chips: Chips) {` | component render test |
| `web_ui/src/components/ChipsRow.moodLust.test.tsx` | 49 | widget test | `function render(chips: Chips) {` | component render test |
| `web_ui/src/components/ChipsRow.needs.test.tsx` | 10 | widget test | `it('renders No needs affected when the facade flags needsUnaffected', () => {` | component render test |
| `web_ui/src/components/ChipsRow.pocketsDirector.test.tsx` | 84 | widget test | `function render(chips: Chips) {` | component render test |
| `web_ui/src/components/ChipsRow.reprocess.test.tsx` | 51 | widget test | `function render(chips: Chips, isLast = true, busy = false) {` | component render test |
| `web_ui/src/components/ChipsRow.rows.test.tsx` | 50 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChipsRow.timeAndScene.test.tsx` | 51 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ChipsRow.touch.test.tsx` | 100 | widget test | `root.render(createElement(ChipsRow, {` | component render test |
| `web_ui/src/components/ChipsRow.zeroDelta.test.tsx` | 48 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ClimateSeasonEditor.climateEnabled.test.tsx` | 44 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ClimateSeasonEditor.test.tsx` | 48 | widget test | `root.render(` | component render test |
| `web_ui/src/components/ContextBudgetModal.test.tsx` | 6 | widget test | `it('colours the Realism Engine section, and a saved "Realism Mode" one, the same', () => {` | component render test |
| `web_ui/src/components/ConversationsDrawer.test.tsx` | 47 | widget test | `root.render(` | component render test |
| `web_ui/src/components/DirectorStrip.test.tsx` | 466 | widget test | `const render = (el: ReturnType<typeof createElement>) => act(() => root.render(el));` | component render test |
| `web_ui/src/components/ExistingChatsOffer.test.tsx` | 87 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/FolderCharacterPicker.placeholder.test.tsx` | 40 | widget test | `root.render(` | component render test |
| `web_ui/src/components/FollowStreamingSettings.test.tsx` | 52 | widget test | `root.render(node);` | component render test |
| `web_ui/src/components/GenerationSettingsFields.contextFloor.test.tsx` | 80 | widget test | `root.render(` | component render test |
| `web_ui/src/components/GenerationSettingsFields.contextLock.test.tsx` | 81 | widget test | `root.render(` | component render test |
| `web_ui/src/components/GenerationSettingsFields.reset.test.tsx` | 65 | widget test | `root.render(` | component render test |
| `web_ui/src/components/GenerationSettingsFields.samplerKnobs.test.tsx` | 99 | widget test | `root.render(` | component render test |
| `web_ui/src/components/GenerationSettingsFields.thinking.test.tsx` | 126 | widget test | `root.render(` | component render test |
| `web_ui/src/components/genPresets/ChatGenerationSection.test.tsx` | 141 | widget test | `root.render(createElement(ChatGenerationSection));` | component render test |
| `web_ui/src/components/genPresets/GenPresetBar.test.tsx` | 153 | widget test | `root.render(` | component render test |
| `web_ui/src/components/genPresets/genPresets.test.ts` | 80 | widget test | `it('spells model keys as the host does', () => {` | component render test |
| `web_ui/src/components/genPresets/GenPresetToast.test.tsx` | 122 | widget test | `root.render(el);` | component render test |
| `web_ui/src/components/GreetingSeedForm.test.tsx` | 166 | widget test | `function render(initial: GreetingSeed \| null, onEmit?: (next: GreetingSeed \| null) => void) {` | component render test |
| `web_ui/src/components/GreyedOut.test.tsx` | 57 | widget test | `root.render(` | component render test |
| `web_ui/src/components/groupSetting/GroupSettingPicker.test.tsx` | 81 | widget test | `act(() => root.render(createElement(Harness, { start })));` | component render test |
| `web_ui/src/components/GrowthPanel.menu.test.tsx` | 194 | widget test | `async function render(el: ReturnType<typeof createElement>) {` | component render test |
| `web_ui/src/components/heatBar.test.tsx` | 207 | widget test | `root.render(` | component render test |
| `web_ui/src/components/IdleUnloadSettings.test.tsx` | 63 | widget test | `root.render(createElement(IdleUnloadSettings));` | component render test |
| `web_ui/src/components/importCharacterLore.test.ts` | 20 | widget test | `it('filters characters by name and entries by any field', () => {` | component render test |
| `web_ui/src/components/ImportCharacterLoreButton.test.tsx` | 99 | widget test | `function render(onImport: (entries: LoreEntry[]) => void) {` | component render test |
| `web_ui/src/components/KeepRecentChatsSettings.test.tsx` | 65 | widget test | `root.render(createElement(KeepRecentChatsSettings));` | component render test |
| `web_ui/src/components/library/CardMenu.keys.test.tsx` | 62 | widget test | `root.render(` | component render test |
| `web_ui/src/components/library/cardMenus.test.ts` | 54 | widget test | `it('puts Manage Chats after Start new chat on a character', () => {` | component render test |
| `web_ui/src/components/library/ChatHistoryModal.test.tsx` | 104 | widget test | `root.render(` | component render test |
| `web_ui/src/components/library/FolderCard.preview.test.tsx` | 97 | widget test | `function render(folder: LibFolder) {` | component render test |
| `web_ui/src/components/library/GroupCard.placeholder.test.tsx` | 55 | widget test | `function render(juniper: Partial<LibGroupMember>) {` | component render test |
| `web_ui/src/components/library/importCardMenu.test.ts` | 17 | widget test | `it('offers Backyard AI .byaf next to PNG/JSON and folder import', () => {` | component render test |
| `web_ui/src/components/library/LibraryCards.placeholder.test.tsx` | 49 | widget test | `function render(char: Partial<LibChar>) {` | component render test |
| `web_ui/src/components/library/LibraryCards.title.test.tsx` | 51 | widget test | `function render(char: Partial<LibChar>) {` | component render test |
| `web_ui/src/components/library/LibraryToolbar.test.tsx` | 100 | widget test | `act(() => root.render(toolbar(false)));` | component render test |
| `web_ui/src/components/library/PersonaSeedNote.test.tsx` | 29 | widget test | `act(() => root.render(createElement(PersonaSeedNote, { seed: { ...seed, hasPortrait: true } })));` | component render test |
| `web_ui/src/components/LoreEntriesEditor.dialog.test.tsx` | 75 | widget test | `act(() => root!.render(createElement(Harness)));` | component render test |
| `web_ui/src/components/lustWording.test.tsx` | 101 | widget test | `root.render(` | component render test |
| `web_ui/src/components/macroInsert.test.ts` | 79 | widget test | `it('returns macro when current string is empty', () => {` | component render test |
| `web_ui/src/components/MessageActions.busyDelete.test.tsx` | 57 | widget test | `function render(isLast: boolean) {` | component render test |
| `web_ui/src/components/MessageActions.inspectPrompt.test.tsx` | 82 | widget test | `function render(m: Message) {` | component render test |
| `web_ui/src/components/MessageActions.lookup.test.tsx` | 102 | widget test | `function render(opts: { web?: boolean; wiki?: boolean; onRegenerate?: ReturnType<typeof vi.fn> }) {` | component render test |
| `web_ui/src/components/MessageActions.mainCharacterRegen.test.tsx` | 177 | widget test | `function render(` | component render test |
| `web_ui/src/components/MessageActions.otherWords.test.tsx` | 82 | widget test | `function render(m: Message) {` | component render test |
| `web_ui/src/components/MessageActions.regenCritique.test.tsx` | 141 | widget test | `function render(onRegenerate = vi.fn()) {` | component render test |
| `web_ui/src/components/MessageActions.regenShortcut.test.tsx` | 105 | widget test | `root.render(` | component render test |
| `web_ui/src/components/MessageActions.speakVoice.test.tsx` | 76 | widget test | `root.render(` | component render test |
| `web_ui/src/components/messageEdit.test.ts` | 43 | widget test | `it('splits paired think from body without tags in either field', () => {` | component render test |
| `web_ui/src/components/MessageEditModal.save.test.tsx` | 165 | widget test | `root.render(props.strict ? createElement(StrictMode, null, node) : node);` | component render test |
| `web_ui/src/components/MessageSideSettings.test.tsx` | 68 | widget test | `root.render(node);` | component render test |
| `web_ui/src/components/milestone/Milestone.test.tsx` | 189 | widget test | `async function render(el: ReturnType<typeof createElement>) {` | component render test |
| `web_ui/src/components/models/graphicsMemory.test.ts` | 22 | widget test | `it('says Automatic by default, and for an older app that sends nothing', () => {` | component render test |
| `web_ui/src/components/models/HardwarePanel.test.tsx` | 63 | widget test | `root.render(createElement(HardwarePanel, { onPickQuery: () => {} }));` | component render test |
| `web_ui/src/components/models/ImageGen.test.tsx` | 339 | widget test | `it('sends the prompt for a Create, and shows the picture with a way to put it in the chat', async () => {` | component render test |
| `web_ui/src/components/models/imageRemote.test.ts` | 56 | widget test | `it('treats Comfy/A1111 filenames as local and Nano ids as remote', () => {` | component render test |
| `web_ui/src/components/models/KoboldChatTemplatePicker.test.tsx` | 65 | widget test | `root.render(createElement(KoboldChatTemplatePicker, {` | component render test |
| `web_ui/src/components/models/KoboldStatusCard.outside.test.tsx` | 62 | widget test | `root.render(createElement(KoboldStatusCard, { onError: () => {} }));` | component render test |
| `web_ui/src/components/models/KoboldStatusCard.refused.test.tsx` | 97 | widget test | `root.render(createElement(KoboldStatusCard, { onError }));` | component render test |
| `web_ui/src/components/models/KoboldStatusCard.short-model.test.tsx` | 72 | widget test | `root.render(createElement(KoboldStatusCard, { onError: () => {} }));` | component render test |
| `web_ui/src/components/models/KoboldStatusCard.speedTest.test.tsx` | 217 | widget test | `root.render(createElement(KoboldStatusCard, { onError: () => {} }));` | component render test |
| `web_ui/src/components/models/KoboldStatusCard.test.tsx` | 119 | widget test | `root.render(createElement(KoboldStatusCard, { onError: () => {} }));` | component render test |
| `web_ui/src/components/models/KoboldStatusCard.unreadable.test.tsx` | 53 | widget test | `root.render(createElement(KoboldStatusCard, { onError: () => {} }));` | component render test |
| `web_ui/src/components/models/KoboldStatusPill.test.tsx` | 53 | widget test | `root.render(createElement(KoboldStatusCard, { onError: () => {} }));` | component render test |
| `web_ui/src/components/models/LocalModels.filter.test.tsx` | 63 | widget test | `root.render(createElement(LocalModels, { isLocal: true, reloadStatus: async () => {}, onError }));` | component render test |
| `web_ui/src/components/models/LocalModels.refused.test.tsx` | 93 | widget test | `root.render(createElement(LocalModels, { isLocal: true, reloadStatus, onError }));` | component render test |
| `web_ui/src/components/models/LocalModels.rescan.test.tsx` | 55 | widget test | `root.render(createElement(LocalModels, { isLocal: true, reloadStatus: async () => {}, onError }));` | component render test |
| `web_ui/src/components/models/ModelCardMarkdown.test.tsx` | 56 | widget test | `act(() => root.render(createElement(ModelCardMarkdown, { source })));` | component render test |
| `web_ui/src/components/models/ModelDownloads.test.tsx` | 154 | widget test | `root.render(` | component render test |
| `web_ui/src/components/models/SpeedTestOverlay.test.tsx` | 358 | widget test | `root.render(createElement(KoboldStatusCard, { onError: () => {} }));` | component render test |
| `web_ui/src/components/models/studio/CivitaiSheet.paging.test.tsx` | 137 | widget test | `it('carries on from the cursor with the words and base first searched', async () => {` | component render test |
| `web_ui/src/components/models/studio/CivitaiSheet.stale.test.tsx` | 78 | widget test | `it('when another base is picked', async () => {` | component render test |
| `web_ui/src/components/models/studio/CivitaiSheet.test.tsx` | 348 | widget test | `it('sends the query, the kind and the base, and shows each result with its picture', async () => {` | component render test |
| `web_ui/src/components/models/studio/DeskModel.loaderSupport.test.tsx` | 32 | widget test | `it('offers confirmation even when the loader cannot be updated locally', () => {` | component render test |
| `web_ui/src/components/models/studio/deskRules.line.test.ts` | 19 | widget test | `it('shows what the desktop says is missing', () => {` | component render test |
| `web_ui/src/components/models/studio/deskRules.test.ts` | 78 | widget test | `it('snap to a multiple of 64 within 256 to 2048', () => {` | component render test |
| `web_ui/src/components/models/studio/ExpressionIntensity.test.tsx` | 34 | widget test | `function render(value: ReactNode) {` | component render test |
| `web_ui/src/components/models/studio/PackBanner.test.tsx` | 112 | widget test | `it('shows a pack that is running, and nothing when there is none', async () => {` | component render test |
| `web_ui/src/components/models/studio/PackDiscardConfirmation.test.tsx` | 38 | widget test | `act(() => root.render(createElement(Panel)));` | component render test |
| `web_ui/src/components/models/studio/PackDraft.workspace.test.tsx` | 110 | widget test | `act(() => root.render(createElement(Workspace)));` | component render test |
| `web_ui/src/components/models/studio/PackPanel.rules.live.test.tsx` | 115 | widget test | `act(() => root.render(createElement(PackPanel, {` | component render test |
| `web_ui/src/components/models/studio/PackPanel.rules.scope.test.tsx` | 64 | widget test | `it('uses local wording once, then lets the next pack use global defaults', async () => {` | component render test |
| `web_ui/src/components/models/studio/PackPanel.test.tsx` | 368 | widget test | `it('sends the character and the choices, and shows the pack that starts', async () => {` | component render test |
| `web_ui/src/components/models/studio/PromptRulesEditor.test.tsx` | 127 | widget test | `root.render(` | component render test |
| `web_ui/src/components/models/studio/RecentShelf.test.tsx` | 167 | widget test | `it('lists what the computer kept and brings a picture back on tap', async () => {` | component render test |
| `web_ui/src/components/models/StudioDesk.buttons.test.tsx` | 242 | widget test | `it('asks the computer to write for the subject, working from what was typed', async () => {` | component render test |
| `web_ui/src/components/models/StudioDesk.comfyFind.test.tsx` | 49 | widget test | `it('is named, and Use this puts it in the address, saved with the password', async () => {` | component render test |
| `web_ui/src/components/models/StudioDesk.connection.test.tsx` | 163 | widget test | `it('is shown, and asks for nothing while it is unchanged', async () => {` | component render test |
| `web_ui/src/components/models/StudioDesk.download.test.tsx` | 116 | widget test | `it('is asked about for the graph on the desk, and selected in the slot the computer names', async () => {` | component render test |
| `web_ui/src/components/models/StudioDesk.picks.test.tsx` | 359 | widget test | `it('lists what the computer has and sends the choice for the mode', async () => {` | component render test |
| `web_ui/src/components/models/StudioDesk.reads.test.tsx` | 210 | widget test | `it('writes nothing when the graph is a saved one and the model is another family', async () => {` | component render test |
| `web_ui/src/components/models/StudioDesk.remote.test.tsx` | 145 | widget test | `it('shows the host, model and sizes, and none of the local knobs', async () => {` | component render test |
| `web_ui/src/components/ModelTransportCard.test.tsx` | 51 | widget test | `root.render(createElement(ModelTransportCard));` | component render test |
| `web_ui/src/components/MoodOnCharacterSettings.test.tsx` | 65 | widget test | `root.render(createElement(MoodOnCharacterSettings));` | component render test |
| `web_ui/src/components/needTone.test.ts` | 24 | widget test | `it('uses the spec numbers', () => {` | component render test |
| `web_ui/src/components/ObjectivesPanel.test.tsx` | 176 | widget test | `function render() {` | component render test |
| `web_ui/src/components/OneShotEvalControl.test.tsx` | 106 | widget test | `root.render(` | component render test |
| `web_ui/src/components/PersonaManager.files.test.tsx` | 123 | widget test | `root.render(createElement(PersonaManager));` | component render test |
| `web_ui/src/components/PersonaManager.form.test.tsx` | 140 | widget test | `root.render(createElement(PersonaManager));` | component render test |
| `web_ui/src/components/PersonaManager.grid.test.tsx` | 154 | widget test | `root.render(createElement(PersonaManager));` | component render test |
| `web_ui/src/components/PocketAddRow.test.tsx` | 114 | widget test | `function render(onAdd: PocketAddFn) {` | component render test |
| `web_ui/src/components/PorchLifeSettings.classicLust.test.tsx` | 61 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.clock.test.tsx` | 47 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.clockOffNote.test.tsx` | 60 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.fahrenheitGate.test.tsx` | 60 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.hierarchy.test.tsx` | 115 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.needsOffer.test.tsx` | 60 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.realism.test.tsx` | 100 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.regate.test.tsx` | 63 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.test.tsx` | 86 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/PorchLifeSettings.timeSkipBridge.test.tsx` | 47 | widget test | `root.render(createElement(PorchLifeSettings));` | component render test |
| `web_ui/src/components/ProcessingOverlay.minimize.test.tsx` | 53 | widget test | `const render = (flags: Partial<typeof NO_PROCESSING>) => act(() => root.render(createElement(` | component render test |
| `web_ui/src/components/ProcessingOverlay.skip.test.tsx` | 123 | widget test | `root.render(createElement(ProcessingOverlay, { p, onCancel, onSkipObjective }));` | component render test |
| `web_ui/src/components/PromptSettingsCard.test.tsx` | 148 | widget test | `root.render(` | component render test |
| `web_ui/src/components/PromptSource.test.tsx` | 79 | widget test | `root.render(createElement(PromptSourceSettings, { state: {}, onDone, onFailed: vi.fn() }));` | component render test |
| `web_ui/src/components/realism/birthday.test.ts` | 11 | widget test | `it('carries YYYY-MM-DD off the detail block', () => {` | component render test |
| `web_ui/src/components/realism/NeedsClockOffNote.test.tsx` | 54 | widget test | `function render(el: ReturnType<typeof createElement>) {` | component render test |
| `web_ui/src/components/realism/pocketsEnabled.test.ts` | 15 | widget test | `it('defaults on so a new card does not silently veto Pockets', () => {` | component render test |
| `web_ui/src/components/realism/pocketsPanel.test.tsx` | 49 | widget test | `function render(initial?: Partial<RealismValues>) {` | component render test |
| `web_ui/src/components/realism/RealismFormSection.work.test.tsx` | 115 | widget test | `function render(initial?: Partial<RealismValues>) {` | component render test |
| `web_ui/src/components/realism/TraitKitEditor.reshape.test.ts` | 42 | widget test | `it('a written Skilled row flipped to Bogey arrives pinned', () => {` | component render test |
| `web_ui/src/components/realism/usePassageOfTime.test.tsx` | 84 | widget test | `await act(async () => root.render(createElement(Probe)));` | component render test |
| `web_ui/src/components/ReceiptJump.test.tsx` | 115 | widget test | `root.render(node);` | component render test |
| `web_ui/src/components/ReprocessNeedsModal.enabled.test.tsx` | 119 | widget test | `function render(enabledNeeds: string[], onSubmit = vi.fn(async () => {})) {` | component render test |
| `web_ui/src/components/ReprocessNeedsModal.feelings.test.tsx` | 158 | widget test | `root.render(` | component render test |
| `web_ui/src/components/rpText.test.ts` | 32 | widget test | `it('colors straight "dialogue" amber (.dlg), keeping its quotes', () => {` | component render test |
| `web_ui/src/components/SidebarLock.reorder.test.tsx` | 146 | widget test | `root.render(` | component render test |
| `web_ui/src/components/SkipConfirmSheet.test.tsx` | 72 | widget test | `function render(p: PendingSkip, onAnswer: (a: SkipAnswer) => void) {` | component render test |
| `web_ui/src/components/StarterWorldsPicker.test.tsx` | 145 | widget test | `function render(onAdded: (worlds: unknown[], name: string) => void, onClose = () => {}) {` | component render test |
| `web_ui/src/components/StepIndicator.many.test.tsx` | 17 | widget test | `function render(steps: string[]) {` | component render test |
| `web_ui/src/components/StepUpFields.persist.test.ts` | 38 | widget test | `it('unchanged hosts and blank keys stay session-only', () => {` | component render test |
| `web_ui/src/components/stoop/StoopVerifiedBadge.test.tsx` | 46 | widget test | `function render(verification: 'gold' \| 'blue' \| 'silver' \| null \| undefined) {` | component render test |
| `web_ui/src/components/ThemeGallerySettings.test.tsx` | 95 | widget test | `root.render(createElement(ThemeGallerySettings));` | component render test |
| `web_ui/src/components/ThemeModeSettings.test.tsx` | 32 | widget test | `act(() => root.render(createElement(ThemeModeSettings)));` | component render test |
| `web_ui/src/components/ToolCallingPill.test.tsx` | 68 | widget test | `root.render(createElement(ToolCallingPill, { support: support as never }));` | component render test |
| `web_ui/src/components/VariantPickerModal.label.test.ts` | 47 | widget test | `root.render(` | component render test |
| `web_ui/src/components/VariantPickerModal.test.ts` | 103 | widget test | `root.render(` | component render test |
| `web_ui/src/components/VoiceMediaSettings.test.tsx` | 257 | widget test | `root.render(createElement(VoiceMediaSettings));` | component render test |
| `web_ui/src/components/WorkerBackendCard.intelMac.test.tsx` | 65 | widget test | `root.render(` | component render test |
| `web_ui/src/components/WorkerBackendCard.kobold.test.tsx` | 102 | widget test | `function render(s: WorkerBackendFields) {` | component render test |
| `web_ui/src/components/WorkerBackendCard.processorLate.test.tsx` | 78 | widget test | `root.render(` | component render test |
| `web_ui/src/components/WorkerBackendCard.swap.test.tsx` | 56 | widget test | `function render(s: WorkerBackendFields) {` | component render test |
| `web_ui/src/components/WorkerBackendCard.test.tsx` | 233 | widget test | `function render(s: WorkerBackendFields, workerApiKey = '') {` | component render test |
| `web_ui/src/composerDraft.test.ts` | 63 | widget test | `it('keys session and owner drafts apart', () => {` | component render test |
| `web_ui/src/groupName.test.ts` | 14 | widget test | `it('lists every member, then counts past three', () => {` | component render test |
| `web_ui/src/hooks/useLibrary.duplicateGroup.test.tsx` | 54 | widget test | `act(() => root.render(createElement(Probe)));` | component render test |
| `web_ui/src/hooks/useLibrary.open.test.tsx` | 79 | widget test | `root.render(wrap(createElement(Probe)));` | component render test |
| `web_ui/src/hooks/useLibrary.personaPick.test.tsx` | 118 | widget test | `act(() => root.render(createElement(Harness)));` | component render test |
| `web_ui/src/hooks/useLibrary.search.test.tsx` | 104 | widget test | `root.render(wrap(createElement(Probe)));` | component render test |
| `web_ui/src/hooks/useLibrary.sort.test.tsx` | 92 | widget test | `root.render(wrap(createElement(Probe)));` | component render test |
| `web_ui/src/hooks/usePorchTransfer.test.ts` | 65 | widget test | `it('adds every file up; imports and skips are a notice, refusals the error', () => {` | component render test |
| `web_ui/src/hooks/useUnsavedChanges.test.tsx` | 117 | widget test | `act(() => root.render(<RouterProvider router={router} />));` | component render test |
| `web_ui/src/lib/seasonCalendar.test.ts` | 73 | widget test | `it('same start day is an overlap', () => {` | component render test |
| `web_ui/src/libraryView.test.ts` | 37 | widget test | `it('rejects unknown stored values', () => {` | component render test |
| `web_ui/src/pages/BackupsPage.test.tsx` | 144 | widget test | `root.render(createElement(BackupsPage));` | component render test |
| `web_ui/src/pages/CharacterEditPage.member.test.tsx` | 256 | widget test | `await act(async () => root.render(<RouterProvider router={router} />));` | component render test |
| `web_ui/src/pages/CharacterEditPage.title.test.tsx` | 126 | widget test | `await act(async () => root.render(<RouterProvider router={router} />));` | component render test |
| `web_ui/src/pages/CharacterEditPage.unsaved.test.tsx` | 161 | widget test | `await act(async () => root.render(<RouterProvider router={router} />));` | component render test |
| `web_ui/src/pages/chat/ChatModelSwitcher.test.tsx` | 270 | widget test | `root.render(createElement(MemoryRouter, null, createElement(ChatModelSwitcher)));` | component render test |
| `web_ui/src/pages/chat/ChatModelSwitcher.worker.test.tsx` | 343 | widget test | `root.render(createElement(MemoryRouter, null, createElement(ChatModelSwitcher)));` | component render test |
| `web_ui/src/pages/chat/editOwnMessageThinking.test.tsx` | 58 | widget test | `function render(index: number) {` | component render test |
| `web_ui/src/pages/chat/PlaceMoveModal.test.tsx` | 38 | widget test | `act(() => root.render(createElement(PlaceMoveModal, { move, onAnswer })));` | component render test |
| `web_ui/src/pages/chat/SceneBackdrop.test.tsx` | 75 | widget test | `act(() => root.render(createElement(SceneBackdrop, { backdrop })));` | component render test |
| `web_ui/src/pages/chat/SceneEffectsCanvas.test.tsx` | 72 | widget test | `act(() => root.render(createElement(SceneEffectsCanvas, { scene: s, generating })));` | component render test |
| `web_ui/src/pages/chat/SceneSkyCanvas.test.tsx` | 82 | widget test | `const render = (s: unknown, generating = false) => act(() => root.render(createElement(Page, { scene: s, generating })))` | component render test |
| `web_ui/src/pages/chat/stoppedReply.test.tsx` | 85 | widget test | `root.render(` | component render test |
| `web_ui/src/pages/chat/transcriptAutoScroll.test.ts` | 18 | widget test | `it('does not move a user-owned scrollTop on stream or new message', () => {` | component render test |
| `web_ui/src/pages/chat/transcriptHeadIdentity.test.ts` | 50 | widget test | `it('rows added below with a repeated last line are not older history', () => {` | component render test |
| `web_ui/src/pages/chat/transcriptWindow.test.ts` | 41 | widget test | `it('opens a long chat on the latest lines', () => {` | component render test |
| `web_ui/src/pages/chat/useChatSend.delete.test.ts` | 94 | widget test | `act(() => root.render(createElement(Page)));` | component render test |
| `web_ui/src/pages/chat/useChatSend.editThinking.test.ts` | 66 | widget test | `act(() => root.render(createElement(Probe)));` | component render test |
| `web_ui/src/pages/chat/useChatSend.failures.test.ts` | 64 | widget test | `await act(async () => root.render(createElement(Probe)));` | component render test |
| `web_ui/src/pages/chat/useChatSend.regenerate.test.ts` | 75 | widget test | `act(() => root.render(createElement(Page)));` | component render test |
| `web_ui/src/pages/chat/useChatSession.libraryChanged.test.tsx` | 8 | widget test | `it('refetches the chat when a card changes in the library', () => {` | component render test |
| `web_ui/src/pages/chat/useChatSession.newChatHold.test.tsx` | 92 | widget test | `root.render(createElement(MemoryRouter, null, createElement(Probe)));` | component render test |
| `web_ui/src/pages/chat/useChatSession.switch.test.tsx` | 192 | widget test | `root.render(createElement(MemoryRouter, null, createElement(Probe)));` | component render test |
| `web_ui/src/pages/chat/useReprocessNeeds.test.ts` | 81 | widget test | `root.render(` | component render test |
| `web_ui/src/pages/chat/useSceneSound.test.tsx` | 99 | widget test | `await act(async () => root.render(createElement(Probe, { scene: scene('rain', false) })));` | component render test |
| `web_ui/src/pages/chatAsideMount.test.tsx` | 101 | widget test | `root.render(wrap(createElement(ChatPage)));` | component render test |
| `web_ui/src/pages/chatHeader.test.tsx` | 247 | widget test | `async function render(width: number) {` | component render test |
| `web_ui/src/pages/chatPlaceholderPortrait.test.tsx` | 126 | widget test | `async function render() {` | component render test |
| `web_ui/src/pages/chatSend.test.ts` | 69 | widget test | `it('posts the line and reports success', async () => {` | component render test |
| `web_ui/src/pages/chatSessionRecovery.test.tsx` | 163 | widget test | `async function render() {` | component render test |
| `web_ui/src/pages/CreateAiCharacterPage.greetings.test.tsx` | 153 | widget test | `root.render(` | component render test |
| `web_ui/src/pages/CreateAiCharacterPage.profile.test.tsx` | 164 | widget test | `function render(entry: string) {` | component render test |
| `web_ui/src/pages/CreateCharacterPage.unsaved.test.tsx` | 82 | widget test | `await act(async () => root.render(<RouterProvider router={router} />));` | component render test |
| `web_ui/src/pages/createGroup/MemberVoicePicks.test.tsx` | 71 | widget test | `root.render(createElement(Harness, { members }));` | component render test |
| `web_ui/src/pages/createGroup/RealismStep.test.tsx` | 268 | widget test | `root.render(createElement(Host));` | component render test |
| `web_ui/src/pages/CreateGroupChatPage.name.test.tsx` | 85 | widget test | `root.render(createElement(MemoryRouter, null, createElement(CreateGroupChatPage)));` | component render test |
| `web_ui/src/pages/CreateGroupChatPage.steps.test.tsx` | 289 | widget test | `root.render(createElement(MemoryRouter, null, createElement(CreateGroupChatPage)));` | component render test |
| `web_ui/src/pages/GroupEditPage.test.tsx` | 171 | widget test | `await act(async () => root.render(<RouterProvider router={router} />));` | component render test |
| `web_ui/src/pages/ImageBatchesOptions.test.tsx` | 39 | widget test | `it('distinguishes duplicate character names by nested folder path', () => {` | component render test |
| `web_ui/src/pages/ImageBatchesPage.test.tsx` | 49 | widget test | `it('prepares additional portraits for multiple characters and reviews a separate retry', async () => {` | component render test |
| `web_ui/src/pages/ImageBatchesRefresh.test.tsx` | 33 | widget test | `it('refreshes externally prepared work until controls unlock', async () => {` | component render test |
| `web_ui/src/pages/ModelsPage.engineRecheck.test.tsx` | 52 | widget test | `root.render(createElement(ModelsPage));` | component render test |
| `web_ui/src/pages/ModelsPage.intelMac.test.tsx` | 93 | widget test | `root.render(createElement(ModelsPage));` | component render test |
| `web_ui/src/pages/ModelsPage.processorLate.test.tsx` | 71 | widget test | `root.render(createElement(ModelsPage));` | component render test |
| `web_ui/src/pages/ModelsPage.restart.test.tsx` | 81 | widget test | `root.render(createElement(ModelsPage));` | component render test |
| `web_ui/src/pages/ModelsPage.stop.test.tsx` | 62 | widget test | `root.render(createElement(ModelsPage));` | component render test |
| `web_ui/src/pages/ModelsPage.stopReason.test.tsx` | 62 | widget test | `root.render(createElement(ModelsPage));` | component render test |
| `web_ui/src/pages/ModelsPage.test.tsx` | 70 | widget test | `root.render(createElement(ModelsPage));` | component render test |
| `web_ui/src/pages/remoteReachability.test.ts` | 18 | widget test | `it('a server that answered before a model was picked is connected, not red', () => {` | component render test |
| `web_ui/src/pages/SettingsPage.intelMac.test.tsx` | 148 | widget test | `root.render(createElement(SettingsPage));` | component render test |
| `web_ui/src/pages/SettingsPage.parity.test.tsx` | 289 | widget test | `root.render(createElement(SettingsPage));` | component render test |
| `web_ui/src/pages/stoop/StoopCardPage.title.test.tsx` | 68 | widget test | `root.render(` | component render test |
| `web_ui/src/pages/stoop/StoopDiscussion.failClosed.test.tsx` | 59 | widget test | `function render(d: StoopCardDetail) {` | component render test |
| `web_ui/src/pages/stoop/stoopNsfwReload.test.tsx` | 100 | widget test | `root.render(wrap(page, path));` | component render test |
| `web_ui/src/pages/story/cast/castEdits.test.ts` | 58 | widget test | `it('adds a character with trimmed fields and an empty dossier', () => {` | component render test |
| `web_ui/src/pages/story/confirmCopy.test.ts` | 72 | widget test | `it('Autopilot writes what is left and promises not to touch the rest', () => {` | component render test |
| `web_ui/src/pages/story/confirmCopyArc.test.ts` | 19 | widget test | `it('says what is rewritten and what is kept', () => {` | component render test |
| `web_ui/src/pages/story/confirmCopyWorld.test.ts` | 58 | widget test | `it('Director: discarding says nothing in the story changes', () => {` | component render test |
| `web_ui/src/pages/story/director/directorShape.test.ts` | 47 | widget test | `it('labels each change by its kind and colours only Prose terracotta', () => {` | component render test |
| `web_ui/src/pages/story/FieldsDialog.unsaved.test.tsx` | 83 | widget test | `root.render(` | component render test |
| `web_ui/src/pages/story/lore/continuity.test.ts` | 73 | widget test | `it('folds loose words onto the fixed set', () => {` | component render test |
| `web_ui/src/pages/story/lore/loreShape.test.ts` | 59 | widget test | `it('counts facts, lore entries and the distinct files they came from', () => {` | component render test |
| `web_ui/src/pages/story/lore/LoreTabs.world.test.tsx` | 60 | widget test | `act(() => root.render(createElement(LoreTab, { p, onRemove: () => {}, placeNames: { conservatory: 'The Conservatory' } }` | component render test |
| `web_ui/src/pages/story/overview/upNext.test.ts` | 99 | widget test | `it('asks for the bible when there is no cast and no acts, and says what the run is doing meanwhile', () => {` | component render test |
| `web_ui/src/pages/story/paragraphs.test.ts` | 10 | widget test | `it('breaks on blank lines only and trims each paragraph', () => {` | component render test |
| `web_ui/src/pages/story/relationships/relationshipEdits.test.ts` | 73 | widget test | `it('creates a pair that is new, with a first history step from a dash', () => {` | component render test |
| `web_ui/src/pages/story/relativeTime.test.ts` | 38 | widget test | `it('says "just now" inside the first minute, and for a time in the future', () => {` | component render test |
| `web_ui/src/pages/story/runlog/jobTimes.test.ts` | 23 | widget test | `it('totals per job in planning, prose, review order', () => {` | component render test |
| `web_ui/src/pages/story/runlog/runLogShape.test.ts` | 45 | widget test | `it('tones a verdict: PASS and OK teal, FAIL and ERROR bad, INVALID and FIXED honey, the rest plain', () => {` | component render test |
| `web_ui/src/pages/story/setup/characterAvatar.placeholder.test.ts` | 14 | widget test | `it('skips the flat placeholder picture, keeps a real one', () => {` | component render test |
| `web_ui/src/pages/story/setup/chatSourceFilter.test.ts` | 69 | widget test | `it('returns everything for an empty search', () => {` | component render test |
| `web_ui/src/pages/story/setup/IdeaStep.world.test.tsx` | 131 | widget test | `await act(async () => root.render(createElement(Harness, { start: emptyDraft() })));` | component render test |
| `web_ui/src/pages/story/setup/SetupRail.test.ts` | 15 | widget test | `it('names a novel once, by its length', () => {` | component render test |
| `web_ui/src/pages/story/setup/worldPick.test.ts` | 44 | widget test | `it('worldLine: the relay\'s line, the stored name before it answers, the gone note', () => {` | component render test |
| `web_ui/src/pages/story/storyEdits.test.ts` | 100 | widget test | `it('shifts the later scenes together with their beats and prose, and renumbers', () => {` | component render test |
| `web_ui/src/pages/story/storyShape.test.ts` | 40 | widget test | `it('labels scenes by sequence and position, like the desktop', () => {` | component render test |
| `web_ui/src/pages/story/studioShell.test.ts` | 34 | widget test | `it('shows scenes written of planned, the cast size and the continuity facts, only when there are some', () => {` | component render test |
| `web_ui/src/pages/story/tocEntries.test.ts` | 41 | widget test | `it('Book: lists the title page, acts and written scenes with their pages', () => {` | component render test |
| `web_ui/src/pages/story/write/writeShape.test.ts` | 62 | widget test | `it('walks scenes in story order and stops at the ends', () => {` | component render test |
| `web_ui/src/pages/worldFromWiki.character.test.ts` | 96 | widget test | `it('chips a chat under 40 as too short and under 100 as short', () => {` | component render test |
| `web_ui/src/pages/WorldFromWikiPage.character.test.tsx` | 139 | widget test | `root.render(` | component render test |
| `web_ui/src/pages/WorldFromWikiPage.startingPlace.test.tsx` | 92 | widget test | `root.render(` | component render test |
| `web_ui/src/pages/WorldFromWikiPage.tools.test.tsx` | 89 | widget test | `root.render(createElement(MemoryRouter, null, createElement(WorldFromWikiPage)));` | component render test |
| `web_ui/src/pages/WorldsPage.blankName.test.tsx` | 98 | widget test | `root.render(createElement(MemoryRouter, null, createElement(WorldsPage)));` | component render test |
| `web_ui/src/pages/WorldsPage.parentPicker.test.tsx` | 429 | widget test | `root.render(createElement(MemoryRouter, null, createElement(WorldsPage)));` | component render test |
| `web_ui/src/pages/WorldsPage.startingPlace.test.tsx` | 185 | widget test | `root.render(createElement(MemoryRouter, null, createElement(WorldsPage)));` | component render test |
| `web_ui/src/pages/WorldsPage.story.test.tsx` | 58 | widget test | `root.render(createElement(MemoryRouter, null, createElement(WorldsPage)));` | component render test |
| `web_ui/src/pages/WorldsPage.unsaved.test.tsx` | 115 | widget test | `await act(async () => root.render(<RouterProvider router={router} />));` | component render test |
| `web_ui/src/presetOwnsContext.test.ts` | 17 | widget test | `(no assertion line)` | component render test |
| `web_ui/src/readingSize.test.ts` | 34 | widget test | `it('returns the default when nothing is saved', () => {` | component render test |
| `web_ui/src/rememberedRemoteModel.test.ts` | 28 | widget test | `it('finds each host its own model, whatever the URL spelling', () => {` | component render test |
| `web_ui/src/remoteApiKeys.test.ts` | 33 | widget test | `it('is false when this host has no saved key', () => {` | component render test |
| `web_ui/src/stoop/stoopApiRefreshLatch.test.ts` | 101 | widget test | `it('a 401 with no refresh token does not disable refresh for later calls', async () => {` | component render test |
| `web_ui/src/stoop/stoopArtFraming.test.tsx` | 50 | widget test | `it('only world tiles carry the landscape class', () => {` | component render test |
| `web_ui/src/stoop/stoopAssetUrl.test.tsx` | 18 | widget test | `it('defaults to the thumb variant', () => {` | component render test |
| `web_ui/src/stoop/stoopCardBody.test.ts` | 41 | widget test | `it('reads group members from raw_member_data or members', () => {` | component render test |
| `web_ui/src/stoop/stoopClimateRegression.test.tsx` | 106 | widget test | `it('uses list metadata without treating an omitted card as climate-on', () => {` | component render test |
| `web_ui/src/stoop/stoopRestoreSession.test.ts` | 39 | widget test | `it('keeps the saved login on a 502 / unreachable hiccup', () => {` | component render test |
| `web_ui/src/styles/avatarFraming.test.ts` | 39 | widget test | `(no assertion line)` | component render test |
| `web_ui/src/styles/chatSelect.test.ts` | 23 | widget test | `it('marks bubble body and thought as selectable', () => {` | component render test |
| `web_ui/src/styles/editorHead.test.ts` | 21 | widget test | `it('the editor title never breaks inside a word', () => {` | component render test |
| `web_ui/src/theme/appearance.test.ts` | 113 | widget test | `it('parses the host block', () => {` | component render test |
| `web_ui/src/theme/appTheme.test.ts` | 52 | widget test | `it("paints the desktop's mode and remembers it for the next load", () => {` | component render test |
| `web_ui/src/theme/bubbleOpacity.test.ts` | 76 | widget test | `root.render(createElement(Probe));` | component render test |
| `web_ui/src/theme/chanceSpin.test.ts` | 89 | widget test | `it('every plan lands on the slot it was given', () => {` | component render test |
| `web_ui/src/theme/colorLiterals.test.ts` | 97 | widget test | `it('no file holds more literals than its baseline', () => {` | component render test |
| `web_ui/src/theme/milestoneBurst.test.ts` | 89 | widget test | `it('hashes a moment id to the same seed as Dart', () => {` | component render test |
| `web_ui/src/theme/moodAtmosphere.test.ts` | 105 | widget test | `it('maps the judge labels to the six tones and nothing else', () => {` | component render test |
| `web_ui/src/theme/sceneBackdropTransition.test.ts` | 65 | widget test | `it('the weather picks the move', () => {` | component render test |
| `web_ui/src/theme/sceneEffectsRender.test.ts` | 97 | widget test | `it('bands the rain by depth, nearest thickest, longest and brightest', () => {` | component render test |
| `web_ui/src/theme/sceneTokens.test.ts` | 75 | widget test | `it('accepts what the desktop sends and nothing else', () => {` | component render test |
| `web_ui/src/userBubbleDialogue.test.ts` | 63 | widget test | `it('re-tints the default orange to read on a green bubble, darker like the text', () => {` | component render test |
| `web_ui/src/utils/reasoningEffort.test.ts` | 51 | widget test | `it('still remaps low/medium to high on the wire for DeepSeek :thinking', () => {` | component render test |
| `web_ui/src/utils/reasoningMarkers.test.ts` | 43 | widget test | `it('leaves plain prose alone', () => {` | component render test |
| `web_ui/src/workerBackend.locality.test.ts` | 51 | widget test | `it('lets a Kobold mouth use another PC', () => {` | component render test |
| `web_ui/src/workerBackend.swap.test.ts` | 20 | widget test | `it('allows dual-local when swap is available', () => {` | component render test |
| `web_ui/src/workerBackend.test.ts` | 46 | widget test | `it('allows API+API, including the same host', () => {` | component render test |
