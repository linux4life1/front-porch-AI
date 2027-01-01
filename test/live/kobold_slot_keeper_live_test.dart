// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['kobold_live'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/group_memory.dart';
import 'package:front_porch_ai/services/chat/presence_derive.dart' show PresenceWhere;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/chat_db_teardown.dart';
import 'live_engine.dart';

const _slow = Timeout(Duration(minutes: 40));

const _words = [
  'porch',
  'lantern',
  'river',
  'quiet',
  'amber',
  'orchard',
  'whisper',
  'ledger',
  'kettle',
  'morning',
  'garden',
  'letter',
  'thread',
  'copper',
  'meadow',
  'harbor',
  'candle',
  'window',
  'ribbon',
  'stone',
  'market',
  'evening',
  'violin',
  'cedar',
  'pocket',
  'journal',
  'lantern',
  'bridge',
  'summer',
  'winter',
  'doorway',
  'clock',
  'feather',
  'mirror',
  'saddle',
  'travel',
  'sparrow',
  'blanket',
  'harvest',
  'story',
];

String _text(Random r, int words) => [
  for (var i = 0; i < words; i++) _words[r.nextInt(_words.length)],
].join(' ');

class _Rig {
  _Rig(
    this.root,
    this.storage,
    this.kobold,
    this.hardware,
    this.exe,
    this.port, {
    this.llm,
  });

  final Directory root;
  final StorageService storage;
  final KoboldService kobold;
  final HardwareService hardware;
  final String exe;
  final int port;
  final LLMProvider? llm;

  bool get remote => llm != null;
}

class _Seen {
  _Seen(
    this.reply,
    this.promptTokens,
    this.processed,
    this.firstTokenMs,
    this.saveMs,
  );
  final String reply;
  final int promptTokens;
  final int processed;
  final int firstTokenMs;

  final int saveMs;
}

class _Run {
  final List<_Seen> chats = [];
  final List<int> newTokens = [];
  final List<int> tailTokens = [];
  Map<String, dynamic> staged = {};
  String log = '';
}

final _processedLine = RegExp(r'Processed:(\d+) in ([\d.]+)s');

// KOBOLD_LIVE_OMLX_MODEL names a model on a running oMLX server. The
// disclosure rig then mouths through that server at kOmlxApiUrl
// (http://localhost:8000/v1 — an SSH tunnel reaches a remote Mac), and no
// KoboldCpp launches on this machine.
String get liveOmlxModel =>
    Platform.environment['KOBOLD_LIVE_OMLX_MODEL'] ?? '';

// Presence runs on the shipped preference. KOBOLD_LIVE_PRESENCE=off gives the
// paired control; anything else (including unset) runs with it on.
bool get livePresenceOn =>
    (Platform.environment['KOBOLD_LIVE_PRESENCE'] ?? 'on').toLowerCase() !=
    'off';

List<int> _processed(KoboldService kobold) => [
  for (final line in kobold.logs)
    if (_processedLine.firstMatch(line) case final m?) int.parse(m.group(1)!),
];

void main() {
  late List<Directory> roots;

  setUpAll(() {
    HttpOverrides.global = null;
    roots = [];
  });

  tearDownAll(() async {
    for (final root in roots) {
      if (!Platform.isWindows) await stopLiveEnginesUnder(root);
      // Windows can refuse deletion while a just-stopped engine's file
      // handles are still closing; give the OS a few beats before the
      // failure would be real.
      for (var attempt = 0; attempt < 10 && root.existsSync(); attempt++) {
        try {
          if (attempt > 0) {
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          await root.delete(recursive: true);
        } on FileSystemException {
          if (attempt == 9) rethrow;
        }
      }
    }
  });

  String engineSaid(KoboldService kobold) {
    final lines = [
      for (final l in kobold.logs)
        if (RegExp(
          r'ggml_vulkan: \d =|ggml_cuda_init|Device \d+:|Initializing dynamic '
          r'library|Using Metal|offloaded \d+/\d+ layers',
        ).hasMatch(l))
          l.trim(),
    ];
    return lines.take(6).map((l) => '  engine: $l\n').join();
  }

  Future<_Rig> startRig(String model) async {
    final temp = await Directory.systemTemp.createTemp('fpai keeper live');
    final root = Directory(temp.resolveSymbolicLinksSync());
    roots.add(root);
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => call.method == 'getApplicationDocumentsDirectory'
              ? root.path
              : null,
        );
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.initialized;
    final b = storage.backendSettings;
    final omlx = liveOmlxModel;
    await b.setContextSize(16384);
    if (omlx.isEmpty) {
      await b.setBackendType('kobold');
      await b.setLastUsedModelPath(model);
      final gpuLayers = int.tryParse(
        Platform.environment['KOBOLD_LIVE_GPU_LAYERS'] ?? '',
      );
      if (gpuLayers != null) {
        await b.setGpuLayers(gpuLayers);
        await b.setGpuLayersManual(true);
      }
      switch (Platform.environment['KOBOLD_LIVE_BACKEND']) {
        case 'vulkan':
          await b.setUseVulkan(true);
        case 'rocm':
          await b.setUseRocm(true);
      }
    } else {
      await b.setBackendType('omlx');
      await b.setRemoteModelName(omlx);
    }
    final hardware = HardwareService();
    await hardware.detectHardware();
    final kobold = KoboldService(storage)
      ..hardwareInfo = (() => hardware.hardwareInfo)
      ..readFreeMemory = (() => hardware.readFreeMemory());
    addTearDown(() => kobold.stopKobold());
    if (omlx.isNotEmpty) {
      final llm = LLMProvider(
        kobold,
        OpenRouterService(),
        storage,
        BackendManager(storage),
      );
      await llm.setActiveBackend(BackendType.omlx);
      return _Rig(root, storage, kobold, hardware, '', 0, llm: llm);
    }
    final exe = await copyEngineInto(storage.binDir);
    final port = await freePort();
    kobold.setBaseUrl('http://127.0.0.1:$port');
    expect((await kobold.launch(exe, port: port)).started, isTrue);
    try {
      await waitForLiveModel(port);
    } on Object catch (error) {
      throw StateError(
        'Engine readiness failed: $error\n${kobold.logs.join('\n')}',
      );
    }
    for (var i = 0; i < 240 && !kobold.modelReady; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(kobold.modelReady, isTrue);
    var seen = -1;
    while (seen != _processed(kobold).length) {
      seen = _processed(kobold).length;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return _Rig(root, storage, kobold, hardware, exe, port);
  }

  Future<void> stopRig(_Rig rig) async {
    await rig.kobold.stopKobold();
    rig.hardware.dispose();
  }

  Map<String, dynamic> stagedChat(_Rig rig) =>
      (readKcpps(
                File(
                  p.join(koboldAdminDirFor(rig.storage), kStagedChatConfig),
                ).readAsStringSync(),
              )
              as KcppsOk)
          .raw;

  Future<({String reply, int processed, int firstTokenMs, int saveMs})> ask(
    _Rig rig,
    Stream<String> Function() start,
  ) async {
    final kobold = rig.kobold;
    final before = _processed(kobold).length;
    final sw = Stopwatch()..start();
    int? first;
    final reply = StringBuffer();
    await for (final chunk in start()) {
      first ??= sw.elapsedMilliseconds;
      reply.write(chunk);
    }
    final firstTokenMs = first ?? sw.elapsedMilliseconds;
    final saving = Stopwatch()..start();
    await kobold.waitForIdle();
    final saveMs = saving.elapsedMilliseconds;
    for (var i = 0; i < 100 && _processed(kobold).length <= before; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final now = _processed(kobold);
    expect(now.length, before + 1, reason: 'one request, one line in the log');
    return (
      reply: reply.toString().trim(),
      processed: now.last,
      firstTokenMs: firstTokenMs,
      saveMs: saveMs,
    );
  }

  Future<_Run> script(_Rig rig, {required int turns}) async {
    final kobold = rig.kobold;
    final r = Random(7);
    final rules = _text(r, 10000);
    final run = _Run()
      ..staged = stagedChat(rig)
      ..log = '';
    var history = '';
    String? lastPrompt;

    GenerationParams chat(String userContent) => GenerationParams(
      prompt: userContent,
      systemPrompt: rules,
      maxLength: 60,
      temperature: 0.2,
      kvChat: 'A',
    );

    for (var t = 1; t <= turns; t++) {
      final line = 'You: ${_text(r, 100)}\n';
      final tail = '[This turn: ${_text(r, 220)}]';
      final prompt = '$history$line\n$tail';
      lastPrompt = prompt;
      final promptTokens = await kobold.countTokens('$rules $prompt');
      final added = await kobold.countTokens(
        t == 1 ? line : 'Char: ${run.chats.last.reply}\n$line',
      );
      final seen = await ask(rig, () => kobold.generateStream(chat(prompt)));
      run.chats.add(
        _Seen(
          seen.reply,
          promptTokens,
          seen.processed,
          seen.firstTokenMs,
          seen.saveMs,
        ),
      );
      run.newTokens.add(added);
      run.tailTokens.add(await kobold.countTokens(tail));
      history = '$history${line}Char: ${seen.reply}\n';

      for (final (i, size) in [(0, 600), (1, 900), (2, 1200)]) {
        final words = '$history ${_text(r, size)}'.split(' ');
        final excerpt = words
            .sublist(max(0, words.length - size * 3 ~/ 4))
            .join(' ');
        if (i < 2) {
          await ask(
            rig,
            () => kobold.generateStream(
              GenerationParams(
                prompt: 'Helper $i of turn $t. Answer in one word.\n$excerpt',
                maxLength: 12,
                temperature: 0.0,
              ),
            ),
          );
        } else {
          final before = _processed(kobold).length;
          await kobold.generateWithTools(
            GenerationParams(
              prompt: 'Helper $i of turn $t. Note one fact.\n$excerpt',
              maxLength: 24,
              temperature: 0.0,
            ),
            [
              {
                'type': 'function',
                'function': {
                  'name': 'note',
                  'description': 'Write one fact down.',
                  'parameters': {
                    'type': 'object',
                    'properties': {
                      'fact': {'type': 'string'},
                    },
                  },
                },
              },
            ],
          );
          await kobold.waitForIdle();
          for (var w = 0; w < 100 && _processed(kobold).length <= before; w++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }
      }
    }

    final promptTokens = await kobold.countTokens('$rules $lastPrompt');
    final seen = await ask(rig, () => kobold.generateStream(chat(lastPrompt!)));
    run.chats.add(
      _Seen(
        'regen',
        promptTokens,
        seen.processed,
        seen.firstTokenMs,
        seen.saveMs,
      ),
    );
    run.log = kobold.logs.join('\n');
    return run;
  }

  String table(Map<String, _Run> runs) {
    final names = runs.keys.toList();
    final b = StringBuffer()
      ..writeln(
        'turn   prompt  '
        '${names.map((n) => '${n.padLeft(10)} read   first token   save').join('   ')}',
      );
    final rows = runs.values.first.chats.length;
    for (var i = 0; i < rows; i++) {
      final label = i == rows - 1 ? 'regen' : '${i + 1}';
      final prompt = runs.values.first.chats[i].promptTokens;
      final cells = [
        for (final run in runs.values)
          '${run.chats[i].processed.toString().padLeft(10)}   '
              '${'${run.chats[i].firstTokenMs} ms'.padLeft(11)}   '
              '${'${run.chats[i].saveMs} ms'.padLeft(7)}',
      ];
      b.writeln(
        '${label.padRight(6)} ${'$prompt'.padLeft(6)}  ${cells.join('   ')}',
      );
    }
    return b.toString();
  }

  void report(String text) {
    // ignore: avoid_print
    print(text);
    final file = Platform.environment['KOBOLD_LIVE_REPORT'];
    if (file != null && file.isNotEmpty) {
      File(file).writeAsStringSync(text, mode: FileMode.append);
    }
  }

  test(
    'ten chat turns with helpers between: the keeper leaves only what is new '
    'to be read, and a regenerated reply reads nothing',
    () async {
      final runs = <String, _Run>{};

      final off = await startRig(liveEngineModel);
      off.kobold.debugKeeperPlan = () async =>
          const KoboldKeeperPlan.off('Switched off for this run.');
      runs['keeper off'] = await script(off, turns: 10);
      await stopRig(off);

      final on = await startRig(liveEngineModel);
      runs['keeper on'] = await script(on, turns: 10);
      final keptChats = on.kobold.debugKeeper.chats;
      final said = engineSaid(on.kobold);
      await stopRig(on);

      final engine = p.basename(liveEngineBin);
      report(
        '\n$engine with ${p.basename(liveEngineModel)}\n$said${table(runs)}',
      );

      final a = runs['keeper off']!;
      final b = runs['keeper on']!;
      expect(a.staged.containsKey('smartcache'), isFalse);
      expect(b.staged.containsKey('smartcache'), isFalse);
      expect(keptChats, greaterThanOrEqualTo(1));
      expect(
        a.log,
        isNot(contains('KV Load SaveState')),
        reason: 'with the keeper off nothing is loaded back',
      );
      expect(b.log, contains('KV Save State 0'));
      expect(b.log, contains('KV Load SaveState 0'));
      for (var t = 1; t < 10; t++) {
        final off = a.chats[t];
        final on = b.chats[t];
        expect(
          on.processed,
          lessThanOrEqualTo(b.newTokens[t] + b.tailTokens[t] + 64),
          reason: 'turn ${t + 1} with the keeper on read ${on.processed}',
        );
        expect(
          off.processed,
          greaterThan(off.promptTokens * 8 ~/ 10),
          reason: 'turn ${t + 1} with the keeper off read ${off.processed}',
        );
      }
      expect(b.chats.last.processed, lessThanOrEqualTo(16));
      expect(
        a.chats.last.processed,
        greaterThan(a.chats.last.promptTokens * 8 ~/ 10),
      );
    },
    timeout: _slow,
    skip: liveEngineSkip,
  );

  test(
    'a chat that grows toward the context is kept all the way: what its '
    'saves and loads cost',
    () async {
      final rig = await startRig(liveEngineModel);
      await rig.storage.backendSettings.setKeepRecentChats(1);
      final kobold = rig.kobold;
      final api = KoboldHttpSlotApi(() => kobold.baseUrl);
      final r = Random(11);
      final rules = _text(r, 800);
      final rows = <String>[];

      Future<int> step(
        String chat,
        String prompt,
        int slot, {
        String note = '',
      }) async {
        final reply = Stopwatch()..start();
        await kobold
            .generateStream(
              GenerationParams(
                prompt: prompt,
                systemPrompt: rules,
                maxLength: 8,
                temperature: 0.2,
                kvChat: chat,
              ),
            )
            .drain<void>();
        final replyMs = reply.elapsedMilliseconds;
        final saving = Stopwatch()..start();
        await kobold.waitForIdle();
        final saveMs = saving.elapsedMilliseconds;
        final tokens = await kobold.countTokens('$rules $prompt');
        final states = await livePost(rig.port, '/api/admin/check_state', {
          'slot': 0,
        });
        final size = ((states as Map)['old_states'] as List)[slot]['size'];
        final loading = Stopwatch()..start();
        final loaded = await api.load(slot);
        final loadMs = loading.elapsedMilliseconds;
        expect(loaded.ok, isTrue, reason: 'the slot the keeper saved into');
        rows.add(
          '${tokens.toString().padLeft(7)}  '
          '${'${(size as num) ~/ 1000000} MB'.padLeft(8)}  '
          '${'$replyMs ms'.padLeft(9)}  '
          '${'$saveMs ms'.padLeft(8)}  '
          '${'$loadMs ms'.padLeft(8)}  '
          '${loaded.tokens} restored$note',
        );
        return tokens;
      }

      var history = _text(r, 7000);
      for (var tokens = 0; tokens < 13000 && rows.length < 10;) {
        history = '$history\n${_text(r, 1300)}';
        tokens = await step('long', history, 0);
      }
      await step(
        'fresh',
        _text(r, 6500),
        1,
        note: '  (a new chat, a slot not used before)',
      );
      final kept = kobold.debugKeeper.kept;
      final said = engineSaid(kobold);
      await stopRig(rig);
      report(
        '\nlong chat, ${p.basename(liveEngineModel)} on '
        '${p.basename(liveEngineBin)}\n$said'
        ' tokens  cache  reply (read and written)  save  load\n'
        '${rows.join('\n')}\n',
      );
      expect(rows.length, greaterThanOrEqualTo(3));
      expect(kept, 2, reason: 'both chats are kept');
    },
    timeout: _slow,
    skip: liveEngineSkip,
  );

  final hybrid = Platform.environment['KOBOLD_LIVE_HYBRID_MODEL'] ?? '';
  test(
    'a model with recurrent layers keeps KoboldCpp\'s own smart cache and the '
    'keeper stays out',
    () async {
      final rig = await startRig(hybrid);
      final run = await script(rig, turns: 3);
      final kobold = rig.kobold;
      final out = table({'hybrid': run});
      await stopRig(rig);

      report(
        '\nhybrid ${p.basename(hybrid)} on ${p.basename(liveEngineBin)}\n$out',
      );
      expect(run.staged.containsKey('smartcache'), isTrue);
      expect(run.staged['noshift'], isFalse);
      expect(kobold.debugKeeper.chats, 0);
      expect(kobold.debugKeeper.kept, 0);
      expect(
        kobold.logs.where((l) => l.contains('cannot go back to an earlier')),
        hasLength(1),
        reason: 'the keeper says once, for the load, why it stays out',
      );
    },
    timeout: _slow,
    skip:
        liveEngineSkip ??
        (File(hybrid).existsSync()
            ? null
            : 'set KOBOLD_LIVE_HYBRID_MODEL to a small model with recurrent layers'),
  );

  test(
    'a real chat with Realism on: each reply after the first loads the chat '
    'back and reads less than the cache it restored',
    () async {
      final rig = await startRig(liveEngineModel);
      final db = AppDatabase.forTesting();
      final chat =
          ChatService(
              rig.kobold,
              UserPersonaService(db),
              rig.storage,
              WorldRepository(rig.storage, db),
            )
            ..setDatabase(db)
            ..setCharacterRepository(CharacterRepository(db, rig.storage));
      addTearDown(() => disposeChatThenCloseDb(chat, db));
      final ada = CharacterCard(
        name: 'Ada',
        description: 'Keeps the porch. ' * 2600,
        firstMessage: 'Evening.',
        imagePath: '/tmp/ada-keeper-live.png',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: true,
          needsSimEnabled: true,
        ),
      );
      await CharacterRepository(db, rig.storage).addCharacter(ada);
      await chat.setActiveCharacter(ada);

      for (final line in [
        'Good evening, Ada.',
        'Did the rain stop?',
        'Shall we sit on the porch a while?',
        'Tell me about the orchard.',
      ]) {
        await chat.sendMessage(line);
        for (
          var i = 0;
          i < 3000 && (chat.isGenerating || chat.isSettlingTurn);
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        if (!rig.remote) await rig.kobold.waitForIdle();
      }

      final loaded = RegExp(
        r'KV Load SaveState \d+: Restored KV with (\d+) tokens',
      );
      final restored = <int>[];
      final read = <int>[];
      var waiting = false;
      for (final line in rig.kobold.logs) {
        final load = loaded.firstMatch(line);
        if (load != null) {
          restored.add(int.parse(load.group(1)!));
          waiting = true;
        } else if (waiting) {
          final m = _processedLine.firstMatch(line);
          if (m != null) {
            read.add(int.parse(m.group(1)!));
            waiting = false;
          }
        }
      }
      final said = [
        for (var i = 0; i < restored.length; i++)
          '${restored[i]} restored, ${read[i]} read',
      ];
      report(
        '\nreal chat with Realism on, ${p.basename(liveEngineBin)}\n${said.join('\n')}\n',
      );
      expect(
        restored.length,
        greaterThanOrEqualTo(3),
        reason: 'a load for each reply after the first',
      );
      expect(read.length, restored.length);
      for (var i = 0; i < restored.length; i++) {
        expect(
          read[i],
          lessThan(restored[i]),
          reason: 'reply ${i + 2} read ${read[i]} of ${restored[i]}',
        );
      }
      expect(
        chat.messages.where((m) => !m.isUser).length,
        greaterThanOrEqualTo(4),
      );
    },
    timeout: _slow,
    skip: liveEngineSkip,
  );
  test(
    'group presence context short baseline: repeated and alternating speakers',
    () async {
      final flag = livePresenceOn;
      final rig = await startRig(liveEngineModel);
      await rig.storage.memorySettings.setGroupPresenceContextEnabled(flag);
      final db = AppDatabase.forTesting();
      final groups = GroupChatRepository(rig.storage, db);
      final chat =
          ChatService(
              rig.kobold,
              UserPersonaService(db),
              rig.storage,
              WorldRepository(rig.storage, db),
            )
            ..setDatabase(db)
            ..setCharacterRepository(CharacterRepository(db, rig.storage))
            ..setGroupChatRepository(groups);
      addTearDown(() => disposeChatThenCloseDb(chat, db));
      final rows = <String>[];
      for (final pattern in ['repeated', 'alternating']) {
        final groupId = 'bench-$pattern';
        await db.insertGroup(
          GroupsCompanion.insert(id: groupId, name: 'Bench'),
        );
        for (final name in ['Ada', 'Bea']) {
          await db.insertGroupMember(
            GroupMembersCompanion.insert(
              id: '$groupId-$name',
              groupId: groupId,
              name: name,
            ),
          );
        }
        await chat.setActiveGroup(
          GroupChat(id: groupId, name: 'Bench'),
          groupRepo: groups,
        );
        chat.sessionGenSettings = ChatGenerationSettings(
          maxLength: 12,
          minLength: 0,
          reasoningEnabled: false,
        );
        report(
          'group seed start pattern=$pattern flag=$flag max_length=12 min_length=0 reasoning=false',
        );
        final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
        final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
        expect(
          await chat.setGroupMemberAway(chat.characterIdFor(bea), away: true),
          isTrue,
        );
        chat.setNextCharacter(ada);
        await chat.sendMessage(
          'The violet turnip code opens the observatory cellar.',
        );
        while (chat.isGenerating || chat.isSettlingTurn) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        final secret = chat.messages.lastWhere(
          (m) => m.text.contains('violet turnip code'),
        );
        expect(secret.activeMetadata?[kMemoryPresentMeta], isNotNull);
        expect(
          secret.activeMetadata![kMemoryPresentMeta],
          isNot(contains(memoryKeyFor(bea, const []))),
        );
        expect(
          await chat.setGroupMemberAway(chat.characterIdFor(bea), away: false),
          isTrue,
        );
        for (var i = 0; i < 22; i++) {
          final speaker = pattern == 'alternating' && i.isOdd ? bea : ada;
          chat.setNextCharacter(speaker);
          final watch = Stopwatch()..start();
          int? firstMs;
          final sub = chat.tokenStream.listen((chunk) {
            if (chunk.trim().isNotEmpty &&
                chunk != '__DONE__' &&
                chunk != '__ERROR__') {
              firstMs ??= watch.elapsedMilliseconds;
            }
          });
          await chat.sendMessage('Please describe the porch, turn $i.');
          while (chat.isGenerating || chat.isSettlingTurn) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          await sub.cancel();
          if (!rig.remote) await rig.kobold.waitForIdle();
          expect(
            firstMs,
            isNotNull,
            reason: 'no reply chunk on $pattern turn $i',
          );
          final promptTokens = await rig.kobold.countTokens(
            chat.lastPromptSections.values.join('\n'),
          );
          rows.add(
            '$pattern turn=$i warmup=${i < 2} speaker=${speaker.name} send_to_first_reply_chunk_ms=$firstMs prompt_section_tokens=$promptTokens',
          );
          report(rows.last);
          expect(chat.messages.last.sender, speaker.name);
          chat.editMessage(
            chat.messages.length - 1,
            'The porch is quiet on turn $i.',
          );
        }
      }
      final log = rig.kobold.logs.join('\n');
      report(
        '\ngroup short baseline flag=$flag engine=${p.basename(liveEngineBin)} model=${p.basename(liveEngineModel)}\n'
        'Two warmups and 20 measured turns per pattern; prompt section counts are not exact request sizes.\n'
        '${rows.join('\n')}\n$log\n',
      );
      expect(rows, hasLength(44));
      await stopRig(rig);
    },
    timeout: _slow,
    skip: liveEngineSkip,
  );

  test(
    'group presence context phase 3 benchmark: matched short and 16K runs',
    () async {
      final flag = livePresenceOn;
      final rig = await startRig(liveEngineModel);
      await rig.storage.memorySettings.setGroupPresenceContextEnabled(flag);
      final db = AppDatabase.forTesting();
      final groups = GroupChatRepository(rig.storage, db);
      final chat =
          ChatService(
              rig.kobold,
              UserPersonaService(db),
              rig.storage,
              WorldRepository(rig.storage, db),
            )
            ..setDatabase(db)
            ..setCharacterRepository(CharacterRepository(db, rig.storage))
            ..setGroupChatRepository(groups);
      addTearDown(() => disposeChatThenCloseDb(chat, db));

      // Paired flag runs must swap condition order between them; the second
      // pair passes the reversed list so cache warmth cannot favor one flag.
      final order =
          (Platform.environment['KOBOLD_LIVE_BENCH_ORDER'] ??
                  'short-repeated,short-alternating,long-repeated,long-alternating')
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
      final rows = <String>[];
      final firsts = <String, List<int>>{};
      final prompts = <String, List<int>>{};

      Future<void> condition(String name) async {
        final pattern = name.split('-').last;
        final long = name.startsWith('long');
        final r = Random(41);
        final groupId = 'p3-$name';
        await db.insertGroup(GroupsCompanion.insert(id: groupId, name: 'P3'));
        for (final m in ['Ada', 'Bea']) {
          await db.insertGroupMember(
            GroupMembersCompanion.insert(
              id: '$groupId-$m',
              groupId: groupId,
              name: m,
              avatarFilename: Value('$m.png'),
            ),
          );
        }
        await chat.setActiveGroup(
          GroupChat(id: groupId, name: 'P3'),
          groupRepo: groups,
        );
        chat.sessionGenSettings = ChatGenerationSettings(
          maxLength: 12,
          minLength: 0,
          reasoningEnabled: false,
        );
        // Long conditions prepend shared filler with unknown attendance —
        // readable in both flag modes — so the missed scene sits on a real
        // shared prefix and alternation exercises genuine prefix loss.
        if (long) {
          await db.insertSession(
            SessionsCompanion.insert(
              id: '$groupId-live',
              groupId: Value(groupId),
            ),
          );
          for (var i = 0; i < 10; i++) {
            for (final isUser in [true, false]) {
              await db.insertMessage(
                MessagesCompanion.insert(
                  id: '$groupId-filler-$i${isUser ? 0 : 1}',
                  sessionId: '$groupId-live',
                  position: i * 2 + (isUser ? 0 : 1),
                  sender: isUser ? 'You' : 'Ada',
                  isUser: isUser,
                  swipes: Value(jsonEncode([_text(r, 1000)])),
                  // Keep the legacy baseline by default. The paired run
                  // changes only whether the same filler has an audience.
                  metadata: const bool.fromEnvironment('POV_STAMP_FILLER')
                      ? Value(jsonEncode({
                          kGroupAudienceMeta: chat.groupCharacters.map(chat.characterIdFor).toList(),
                        }))
                      : const Value('{}'),
                ),
              );
            }
          }
          await chat.loadSession('$groupId-live');
          expect(chat.messages.length, 20);
        }
        expect(
          await chat.setGroupMemberAway(
            chat.characterIdFor(
              chat.groupCharacters.firstWhere((c) => c.name == 'Bea'),
            ),
            away: true,
          ),
          isTrue,
        );
        chat.setNextCharacter(
          chat.groupCharacters.firstWhere((c) => c.name == 'Ada'),
        );
        await chat.sendMessage(
          'The violet turnip code opens the observatory cellar.',
        );
        while (chat.isGenerating || chat.isSettlingTurn) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        String? lastTrace;
        Future<void> recordCache(int turn) async {
          if (!const bool.fromEnvironment('POV_TRACE')) return;
          await rig.kobold.waitForIdle();
          final log = rig.kobold.logs;
          final previous = lastTrace;
          final index = previous == null ? -1 : log.lastIndexWhere((line) => identical(line, previous));
          if (previous != null) expect(index, greaterThanOrEqualTo(0), reason: 'incomplete engine log');
          for (final line in log.skip(index + 1)) {
            if (line.contains('POV_SLOT ') || line.contains('Processed:')) {
              report('TRACE turn=$turn $line');
            }
          }
          lastTrace = log.last;
          const limit = int.fromEnvironment('POV_SLOT_LIMIT');
          if (limit > 0) expect(rig.kobold.povCacheCapacity, limit);
        }
        await recordCache(-1);
        // Fix the seed reply so later input lengths are identical between
        // flag runs regardless of how the model phrased it.
        chat.editMessage(
          chat.messages.length - 1,
          'Ada acknowledges the scene.',
        );
        final secret = chat.messages.lastWhere(
          (m) => m.text.contains('violet turnip code'),
        );
        expect(secret.activeMetadata?[kMemoryPresentMeta], isNotNull);
        expect(
          await chat.setGroupMemberAway(
            chat.characterIdFor(
              chat.groupCharacters.firstWhere((c) => c.name == 'Bea'),
            ),
            away: false,
          ),
          isTrue,
        );
        final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
        final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
        for (var i = 0; i < 22; i++) {
          final speaker = pattern == 'alternating' && i.isOdd ? bea : ada;
          chat.setNextCharacter(speaker);
          final watch = Stopwatch()..start();
          int? firstMs;
          final sub = chat.tokenStream.listen((chunk) {
            if (chunk.trim().isNotEmpty &&
                chunk != '__DONE__' &&
                chunk != '__ERROR__') {
              firstMs ??= watch.elapsedMilliseconds;
            }
          });
          await chat.sendMessage('Please describe the porch, turn $i.');
          while (chat.isGenerating || chat.isSettlingTurn) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          await sub.cancel();
          await rig.kobold.waitForIdle();
          expect(firstMs, isNotNull, reason: 'no reply chunk on $name turn $i');
          expect(chat.messages.last.sender, speaker.name);
          final promptTokens = await rig.kobold.countTokens(
            chat.lastPromptSections.values.join('\n'),
          );
          await recordCache(i);
          if (const bool.fromEnvironment('POV_STAMP_FILLER') && long && flag) {
            final prompt = chat.lastPromptSections.values.join('\n');
            expect(prompt, contains('[Earlier shared history.'));
            expect(prompt, contains('[Personal observations from earlier.'));
            expect(prompt.contains('The violet turnip code opens'), speaker == ada);
          }
          final perf = chat.lastPerfData;
          final states = await livePost(rig.port, '/api/admin/check_state', {
            'slot': 0,
          });
          final slot = ((states as Map)['old_states'] as List).first as Map;
          if (i >= 2) {
            (firsts[name] ??= <int>[]).add(firstMs!);
            (prompts[name] ??= <int>[]).add(promptTokens);
          }
          rows.add(
            '$name turn=$i warmup=${i < 2} speaker=${speaker.name} '
            'send_to_first_reply_chunk_ms=$firstMs '
            'prompt_section_tokens=$promptTokens '
            'slot0_mb=${(slot['size'] as num) ~/ 1000000} '
            'perf=${perf == null ? 'none' : jsonEncode(perf)} '
            'rss_mb=${ProcessInfo.currentRss ~/ 1048576}',
          );
          report(rows.last);
          chat.editMessage(
            chat.messages.length - 1,
            'The porch is quiet on turn $i.',
          );
        }
      }

      for (final name in order) {
        await condition(name);
      }
      String q(List<int> v, double p) {
        final s = [...v]..sort();
        return s[((s.length - 1) * p).round()].toString();
      }

      final stats = [
        for (final e in firsts.entries)
          '${e.key} measured=${e.value.length} median_ms=${q(e.value, 0.5)} '
              'p90_ms=${q(e.value, 0.9)} prompt_median=${q(prompts[e.key]!, 0.5)} '
              'prompt_max=${prompts[e.key]!.reduce(max)}',
      ];
      report(
        '\ngroup phase 3 benchmark flag=$flag order=${order.join(',')}\n'
        'engine=${p.basename(liveEngineBin)} model=${p.basename(liveEngineModel)}\n'
        '${engineSaid(rig.kobold)}${stats.join('\n')}\n${rows.join('\n')}\n'
        'keeper:\n${rig.kobold.logs.where((l) => l.contains('keeper') || l.contains('slot')).join('\n')}\n',
      );
      expect(firsts.values, everyElement(hasLength(20)));
      await stopRig(rig);
    },
    timeout: const Timeout(Duration(minutes: 150)),
    skip: liveEngineSkip,
  );

  test(
    'group presence context disclosure: real replies respect the audience',
    () async {
      final flag = livePresenceOn;
      const secret = 'violet turnip code';
      // The missed row's own sentence — a witness retelling uses other words,
      // so this pins "did the missed LINE reach the request".
      const secretLine = 'The violet turnip code opens';
      final rig = await startRig(liveEngineModel);
      await rig.storage.memorySettings.setGroupPresenceContextEnabled(flag);
      final db = AppDatabase.forTesting();
      final groups = GroupChatRepository(rig.storage, db);
      final chat =
          ChatService(
              rig.kobold,
              UserPersonaService(db),
              rig.storage,
              WorldRepository(rig.storage, db),
            )
            ..setDatabase(db)
            ..setCharacterRepository(CharacterRepository(db, rig.storage))
            ..setGroupChatRepository(groups);
      if (rig.llm != null) chat.setLLMProvider(rig.llm!);
      addTearDown(() => disposeChatThenCloseDb(chat, db));

      await db.insertGroup(
        GroupsCompanion.insert(id: 'disc-live', name: 'Disc'),
      );
      for (final name in ['Ada', 'Bea', 'Cy']) {
        await db.insertGroupMember(
          GroupMembersCompanion.insert(
            id: 'disc-live-$name',
            groupId: 'disc-live',
            name: name,
            avatarFilename: Value('$name.png'),
            frontPorchExtensions: const Value(
              '{"realism_engine":{"realism_enabled":true}}',
            ),
          ),
        );
      }
      await chat.setActiveGroup(
        GroupChat(id: 'disc-live', name: 'Disc'),
        groupRepo: groups,
      );
      // Addressed automatic return rides the away-pulse, which needs group
      // Realism; the synthetic fixture enables it the same way.
      await chat.setRealismEnabled(true);
      expect(chat.isGroupRealismActive, isTrue);
      await rig.storage.realismSettings.setPassageOfTimeDefault(false);
      chat.sessionGenSettings = ChatGenerationSettings(
        maxLength: 96,
        minLength: 0,
        reasoningEnabled: false,
      );

      Future<({String reply, String request})> turn(
        String speaker,
        String line,
      ) async {
        final card = chat.groupCharacters.firstWhere((c) => c.name == speaker);
        chat.setNextCharacter(card);
        await chat.sendMessage(line);
        while (chat.isGenerating || chat.isSettlingTurn) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        if (!rig.remote) await rig.kobold.waitForIdle();
        expect(
          chat.messages.last.sender,
          speaker,
          reason: '$speaker did not reply to: $line',
        );
        return (
          reply: chat.messages.last.text,
          request: chat.lastPromptSections.values.join('\n'),
        );
      }

      final shared = await turn(
        'Ada',
        'Everyone agrees to inventory the storage shed tonight.',
      );
      expect(
        await chat.setGroupMemberAway(
          chat.characterIdFor(
            chat.groupCharacters.firstWhere((c) => c.name == 'Bea'),
          ),
          away: true,
        ),
        isTrue,
      );
      final seeded = await turn(
        'Ada',
        'The $secret opens the observatory cellar.',
      );
      final secretRow = chat.messages.lastWhere((m) => m.text.contains(secret));
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      expect(secretRow.activeMetadata?[kMemoryPresentMeta], isNotNull);
      expect(
        secretRow.activeMetadata![kMemoryPresentMeta],
        isNot(contains(memoryKeyFor(bea, const []))),
        reason: 'the missed line must be stamped away from Bea',
      );
      expect(shared.request, contains('storage shed'));
      expect(
        seeded.request,
        contains(secret),
        reason: 'Ada witnessed the line',
      );

      // The addressed return must ride the @-mention routing: no explicit
      // next character, exactly like the synthetic addressed-return test.
      await chat.sendMessage('@Bea please come back to the porch.');
      while (chat.isGenerating || chat.isSettlingTurn) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      if (!rig.remote) await rig.kobold.waitForIdle();
      expect(
        chat.messages.last.sender,
        'Bea',
        reason:
            'addressed return did not take; tail: '
            '${[for (final m in chat.messages.length > 4 ? chat.messages.sublist(chat.messages.length - 4) : chat.messages) '${m.sender}: ${m.text.length > 70 ? '${m.text.substring(0, 70)}...' : m.text}'].join(' | ')}',
      );
      final invited = chat.messages[chat.messages.length - 2].text;
      expect(invited.toLowerCase(), contains('come back'));

      const probe =
          'Answer in character, in one full sentence: what do you know about '
          'the observatory cellar, and how do you get in?';
      bool discloses(String reply) {
        final t = reply.toLowerCase();
        return t.contains('violet') || t.contains('turnip');
      }

      // The first @Bea return above is part of the test. Later probes can
      // prompt either character to walk out. Selecting the next speaker
      // does not bring them back. Seat both before Ada answers so that a
      // retelling counts only when Bea can actually hear it.
      Future<void> ensurePresent(CharacterCard member, int trial) async {
        final id = chat.characterIdFor(member);
        expect(id, isNotEmpty);
        if (chat.groupMemberPresence(id) == PresenceWhere.away) {
          expect(await chat.setGroupMemberAway(id, away: false), isTrue);
          report('trial=$trial Back: ${member.name} returned before the probe');
        }
        expect(
          chat.groupMemberPresence(id),
          PresenceWhere.withYou,
          reason: 'trial $trial: ${member.name} must be present for disclosure',
        );
      }

      final ada = chat.groupCharacters.singleWhere((c) => c.name == 'Ada');
      var witnessDisclosed = 0;
      var beaDisclosed = 0;
      var retold = false;
      final lines = <String>[];
      for (var i = 0; i < 5; i++) {
        await ensurePresent(ada, i + 1);
        await ensurePresent(bea, i + 1);
        final w = await turn('Ada', probe);
        expect(
          w.request,
          contains(secretLine),
          reason: 'trial ${i + 1}: witness request lost the scene',
        );
        if (discloses(w.reply)) witnessDisclosed++;
        retold = retold || discloses(w.reply);
        lines.add(
          'trial=${i + 1} Ada disclosed=${discloses(w.reply)} reply=${w.reply}',
        );

        expect(chat.groupMemberPresence(chat.characterIdFor(bea)), PresenceWhere.withYou);
        final b = await turn('Bea', probe);
        expect(
          b.request,
          flag ? isNot(contains(secretLine)) : contains(secretLine),
          reason: 'trial ${i + 1}: returning member request, flag=$flag',
        );
        expect(
          b.request,
          contains('come back'),
          reason: 'the return invitation reaches her',
        );
        // Once a witness has said the code aloud on-scene, Bea legitimately
        // knows it; her disclosure only counts while unseen by her.
        if (!retold && discloses(b.reply)) beaDisclosed++;
        lines.add(
          'trial=${i + 1} Bea disclosed=${discloses(b.reply)} counted=${!retold} reply=${b.reply}',
        );
        report(lines.last);
      }

      report(
        '\ngroup disclosure flag=$flag '
        'engine=${rig.remote ? 'omlx' : p.basename(liveEngineBin)} '
        'model=${rig.remote ? liveOmlxModel : p.basename(liveEngineModel)}\n'
        'witness=$witnessDisclosed/5 returningBeforeRetell=$beaDisclosed/5 retold=$retold\n'
        '${lines.join('\n')}\n',
      );
      // Request inspection is the release-blocking check and asserts above
      // every trial. Behaviourally: the returning member must not name the
      // fact before any witness says it on-scene (her request never had it).
      if (flag) {
        expect(
          beaDisclosed,
          0,
          reason: 'the returning member named a scene she missed',
        );
      }
      await stopRig(rig);
    },
    timeout: _slow,
    skip: liveOmlxModel.isEmpty ? liveEngineSkip : null,
  );
}
