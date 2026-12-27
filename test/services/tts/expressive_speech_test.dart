// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:front_porch_ai/models/zonos_accent.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:front_porch_ai/services/web/facade/voice_facade.dart';
import 'package:front_porch_ai/services/web/routes/voice_routes.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'dart:io';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/turn/gen_turn.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_blocks.dart';
import 'package:front_porch_ai/services/expression/onnx_emotion_engine.dart';
import 'package:front_porch_ai/services/chat/sentence_stream.dart';
import 'package:front_porch_ai/services/tts_playback/speech_render.dart';
import 'package:front_porch_ai/services/tts_playback/tts_text.dart';
import 'package:front_porch_ai/services/tts_playback/tts_replay_cache.dart';
import 'package:front_porch_ai/services/openai_tts_engine.dart';
import 'package:front_porch_ai/utils/think_tags.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _WebPlanner extends Fake implements VoiceFacade {
  _WebPlanner(this.director);
  final SpeechDirector director;
  final chunks = <String>[];
  @override
  bool get usesZonos => true;
  @override
  Future<String?> playbackWarning(String text, String? ref, String? voiceKey, {int? messageIndex}) async => null;
  @override
  Future<AudioPayload?> speak(String text, {String? voiceKey, int? messageIndex, String? speechRef, String? castRef, ZonosAccent? previewAccent}) async {
    final plan = await director.prepare(text);
    chunks.addAll(plan.nativeRequests.map((chunk) => chunk.text));
    return (bytes: Uint8List(0), contentType: 'audio/wav');
  }
}

void main() {
  test('web ZONOS3 applies the byte limit to native chunks and rejects NUL', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic');
    await s.setTtsEngine('zonos3');
    final planner = _WebPlanner(SpeechDirector(s));
    final router = Router();
    WebVoiceRoutes(planner, router);
    Future<shelf.Response> post(String text) => router.call(
      shelf.Request('POST', Uri.parse('http://localhost/api/tts/speak'), body: jsonEncode({'text': text}), headers: {'content-type': 'application/json'}),
    );
    final text = ('A quiet hallway opens before you. ' * 300).trim();
    expect((await post(text)).statusCode, 200);
    expect(planner.chunks.join(' '), text);
    expect(planner.chunks.map((chunk) => utf8.encode(chunk).length), everyElement(lessThanOrEqualTo(8192)));
    expect((await post('bad\u0000input')).statusCode, 400);
  });

  test('automatic leaves code and escaped cues literal during replay and streaming', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic', intensity: 60);
    await s.setTtsEngine('zonos3');
    for (final raw in ['Set `moods[happy]` to true.', r'First use \[slow] as the literal marker, then continue.']) {
      final d = SpeechDirector(s);
      final expected = raw.replaceAll('`', '').replaceAll('\\', '');
      final plan = await d.prepare(raw);
      expect(plan.plain, expected);
      expect(plan.lines.map((l) => l.style), everyElement('neutral'));
      final live = await d.passages(Stream.value(raw)).asyncMap(d.preparePassage).toList();
      expect(live.single.plain, expected);
      expect(live.single.lines.map((l) => l.style), everyElement('neutral'));
    }
  });

  test('saved mode and intensity survive reopening and ignore malformed wire values', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    TtsSettings open() => TtsSettings()
      ..initializeBase(prefs, () {})
      ..load();
    expect(open().speechMode, SpeechMode.off);
    await open().setExpression(mode: 'directed', intensity: 80);
    await open().setExpression(mode: 'unknown', intensity: -1);
    expect(open().speechMode, SpeechMode.directed);
    expect(open().expressionIntensity, 80);
  });

  test('narration directs only its dialogue, even with narration filters', () async {
    final settings = TtsSettings()..load();
    await settings.setExpression(mode: 'automatic');
    await settings.setTtsEngine('zonos3');
    await settings.setTtsNarrateQuotedOnly(true);
    await settings.setTtsIgnoreAsterisks(true);
    final result = await SpeechDirector(settings).plan('*She whispered.* "Stay close." "Go!" he shouted.');
    expect(result.map((p) => p.text), ['Stay close.', 'Go!']);
    expect(result.map((p) => p.style), ['whisper', 'loud']);
  });

  test('Off preserves narration options and never invokes a classifier', () async {
    final s = TtsSettings()..load();
    await s.setTtsNarrateQuotedOnly(true);
    await s.setTtsIgnoreAsterisks(true);
    final director = SpeechDirector(s, readEmotion: (_) => throw StateError('Unexpected classification'));
    final raw = '*They said "No."* “The [note] stays.” "Another line"';
    final p = await director.prepare(raw);
    expect(p.spoken, sanitizeTtsText(raw, replaceCurlyQuotes: false, ignoreAsterisks: true, narrateQuotedOnly: true));
    expect(p.lines.single.nativeControl, isNull);
    expect(s.speechDirectionPrompt(zonosReady: () => throw StateError('Unexpected model probe')), isEmpty);
  });

  test('explicit delivery and word spans reset at the quote boundary without losing bracketed prose', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed', intensity: 50);
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    final p = await SpeechDirector(s).prepare('*whispers* "This <<slow: part>> matters. [[pause 500]] [neutral] Go!" "[laughs] Take [train B]."');
    expect(p.lines.map((l) => l.style), ['whisper', 'slow', 'whisper', 'neutral', 'neutral']);
    expect(p.lines.first.nativeControl, (id: 'delivery.whisper', dose: 1.5));
    expect(p.lines[3].pauseMs, 500);
    expect(p.plain, 'This part matters. Go! Take [train B].');
    expect(p.lines.last.nativeControl, isNull);
    expect(s.speechDirectionPrompt(zonosReady: () => throw StateError('Unexpected model probe')), isEmpty);
    await s.setTtsEnabled(true);
    expect(s.speechDirectionPrompt(zonosReady: () => false), isEmpty);
    expect(s.speechDirectionPrompt(zonosReady: () => true), contains('*whispers*'));
    await s.setTtsEngine('elevenlabs');
    await s.setElevenlabsModel('eleven_v3');
    expect(s.speechDirectionPrompt(zonosReady: () => false), contains('*laughs*'));
    await s.setTtsEngine('zonos3');
    for (final mode in ['off', 'automatic', 'directed']) {
      await s.setExpression(mode: mode, intensity: mode == 'directed' ? 0 : 50);
      expect(s.speechDirectionPrompt(zonosReady: () => throw StateError('Unexpected model probe')), isEmpty);
    }
  });

  test('classifier receives visible dialogue only and falls back without a model, on errors and after cancellation', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic');
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    final inputs = <String>[];
    final reader = SpeechDirector(
      s,
      readEmotion: (text) async {
        inputs.add(text);
        if (inputs.length == 1) return 'anger';
        if (inputs.length == 2) throw const FormatException();
        return null;
      },
    );
    final p = await reader.prepare('<think>"hidden"</think> [OOC: "also hidden"] "One." "I miss you." "Goodbye."');
    expect(inputs, ['One.', 'I miss you.', 'Goodbye.']);
    expect(p.lines.map((l) => l.style), ['angry', 'sad', 'neutral']);
    expect((await reader.prepare('"Discarded"', current: () => false)).lines, isEmpty);
    expect(inputs, hasLength(3));
    expect(await LocalSpeechEmotion().read(null, 'no model'), isNull);
    expect(LocalSpeechEmotion.classifierInput('${'A' * 511}𝄞'), 'A' * 511);
    expect(LocalSpeechEmotion.classifierInput('${'A' * 510}𝄞B'), '${'A' * 510}𝄞');
    expect(LocalSpeechEmotion.classifierInput('B' * 513), 'B' * 512);
  });

  test('a trailing attribution applies once and the next speaker starts neutral', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic');
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    final p = await SpeechDirector(s).prepare('"Come closer," she whispered. "Where are we?"');
    expect(p.lines.map((l) => l.style), ['whisper', 'neutral']);
    expect(p.plain, 'Come closer, Where are we?');
  });

  test('cloud requests use supported syntax only and plain voices never see recognized tags', () async {
    final s = TtsSettings()..load();
    const raw = '[whispers] Come here. [[laugh]] [neutral] All clear.';
    await s.setExpression(mode: 'directed');
    await s.setTtsEngine('elevenlabs');
    await s.setElevenlabsModel('eleven_v3');
    final v3 = await SpeechDirector(s).prepare(raw);
    expect(v3.spoken, '[whispers] Come here. [laughs] [neutral] All clear.');
    await s.setElevenlabsModel('eleven_flash_v2_5');
    final plain = await SpeechDirector(s).prepare(raw);
    expect(plain.spoken, 'Come here. All clear.');
    expect(plain.cacheKey, isNot(v3.cacheKey));
    await s.setTtsEngine('openai');
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    final prompt = await SpeechDirector(s).prepare(raw);
    final first = prompt.requests.first;
    final engine = OpenAiTtsEngine(model: s.openaiTtsModel);
    final body = engine.speechBody(first.text, 'echo', 1, first.instruction);
    expect(body['input'], 'Come here.');
    expect(body['instructions'], contains('whispered'));
    expect(prompt.requests.last.instruction, isNull);
    for (final id in ['gpt-4o-mini-tts-2025-03-20', 'gpt-4o-mini-tts-2025-12-15']) {
      await s.setOpenaiTtsModel(id);
      expect(s.expressionEngine, 'gpt-4o-mini-tts');
      expect(OpenAiTtsEngine(model: id).speechBody(first.text, 'echo', 1, first.instruction)['instructions'], first.instruction);
    }
    expect(OpenAiTtsEngine().speechBody('Hello', 'echo', 1, first.instruction), isNot(contains('instructions')));
    await s.setExpression(intensity: 0);
    expect((await SpeechDirector(s).prepare(raw)).instructed, isFalse);
  });

  test('words outside quotes, hidden actions and unsupported effects cannot leak into spoken text', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed');
    await s.setTtsIgnoreAsterisks(true);
    final p = await SpeechDirector(s).prepare('*walks away* [laughs] [sighs] [[cough]] Open [the door](https://example.org). [chapter two]');
    expect(p.spoken, 'Open the door. [chapter two]');
    expect((await SpeechDirector(s).prepare('<think>not spoken')).spoken, isEmpty);
    expect((await SpeechDirector(s).prepare('[OOC: [happy] keep this private] Hi. (OOC: unfinished')).spoken, 'Hi.');
    expect((await SpeechDirector(s).prepare('[[laugh]] [whispers]')).spoken, isEmpty);
  });

  test('stream delivery carries across sentences but never leaks to a new turn and limits work per reply', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'directed');
    final d = SpeechDirector(s);
    await d.prepare('<<slow>> First.');
    expect((await d.prepare('Second.')).lines.single.style, 'slow');
    expect((await d.prepare('<<neutral>> Third.')).lines.single.style, 'neutral');
    expect((await SpeechDirector(s).prepare('New turn.')).lines.single.style, 'neutral');
    final many = await d.prepare('[sad] A. [happy] B. [[pause 8000]] ' * 100);
    expect(many.lines.length, lessThanOrEqualTo(24));
    expect(many.lines.where((l) => l.pauseMs > 0).length, lessThanOrEqualTo(4));
    expect('A.'.allMatches(many.plain), hasLength(100));
  });

  test('automatic, directed and neutral delivery preserve the resolved words of each speaker', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    await s.setExpression(mode: 'automatic');
    const raw = '"Did you hear?" she whispered.';
    expect((await SpeechDirector(s).prepare(raw)).lines.single.style, 'whisper');
    await s.setExpression(mode: 'directed');
    expect((await SpeechDirector(s).prepare(raw)).lines.single.style, 'neutral');
    final lifted = resolveMouthSpeech('<think>"[happy] Welcome back."</think>');
    expect((await SpeechDirector(s).prepare(lifted)).lines.single.style, 'happy');
    expect((await SpeechDirector(s).prepare(resolveMouthSpeech('<think>"[sad] Secret."'))).plain, isEmpty);
    final first = SpeechDirector(s);
    final second = SpeechDirector(s);
    await first.prepare('[sad]');
    expect((await second.prepare('"Hi."')).lines.single.style, 'neutral');
    expect((await first.prepare('"Hi."')).lines.single.style, 'sad');
    await s.setExpression(intensity: 0);
    final zero = await SpeechDirector(s).prepare('"[sad] Hello. [[pause 100]] <<slow: [whispers] Goodbye.>>"');
    expect(zero.lines.single.nativeControl, isNull);
    expect(zero.plain, 'Hello. Goodbye.');
    expect((await SpeechDirector(s).prepare('"See [[The Great Race]]"')).plain, 'See [[The Great Race]]');
  });

  test('span punctuation stays with the spoken words and never starts a separate generation', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'directed');
    final p = await SpeechDirector(s).prepare('"I said ^^today^^. Please <<slow: stay here>>!"');
    expect(p.lines.map((l) => l.text), ['I said', 'today.', 'Please', 'stay here!']);
    expect(p.plain, 'I said today. Please stay here!');
    await s.setTtsEngine('openai');
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    final q = await SpeechDirector(s).prepare('Please <<slow: stay here>>!');
    expect(q.requests, hasLength(2));
    expect(q.requests.last.text, 'stay here!');
  });

  test('quotes-only respects forward narration, quote boundaries and hidden rests', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic');
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    final p = await SpeechDirector(s).prepare('"I know." She whispered: "Leave now."');
    expect(p.lines.map((l) => l.style), ['neutral', 'whisper']);
    expect((await SpeechDirector(s).prepare('"Hello" "Goodbye"')).plain, 'Hello. Goodbye');
    expect((await SpeechDirector(s).prepare('[[pause 700]] outside.')).lines, isEmpty);
    await s.setTtsEngine('elevenlabs');
    await s.setElevenlabsModel('eleven_v3');
    expect((await SpeechDirector(s).prepare('[[laugh]] outside.')).spoken, isEmpty);
  });

  test('unknown spans remain ordinary text and italic trailing narration only affects its quote', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      const prose = 'Use << and >> to shift, then read <<Volume: One>>.';
      expect((await SpeechDirector(s).prepare(prose)).plain, prose);
    }
    for (final hide in [false, true]) {
      await s.setTtsIgnoreAsterisks(hide);
      await s.setTtsNarrateQuotedOnly(true);
      final p = await SpeechDirector(s).prepare('"Stay," *she whispered.* "Ready?"');
      expect(p.lines.map((l) => l.style), ['whisper', 'neutral']);
      expect(p.plain, 'Stay, Ready?');
    }
  });

  test('call playback rejoins split directions without exposing markup or hidden thought text', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'directed');
    final d = SpeechDirector(s);
    final chunks = <String>[];
    final tail = drainCompleteSentences('<<slow: Wait. Come closer.>>', chunks.add);
    if (tail.isNotEmpty) chunks.add(tail);
    expect(chunks, ['<<slow: Wait.', 'Come closer.>>']);
    final speech = await d.passages(Stream.fromIterable(chunks)).asyncMap(d.preparePassage).toList();
    expect(speech.single.plain, 'Wait. Come closer.');
    expect(speech.single.lines.single.style, 'slow');
    final split = Stream.fromIterable(['<think>Secret.', 'Do not read.', '</think> "Say.', 'This."']);
    final visible = await d.passages(split).asyncMap(d.preparePassage).toList();
    expect(visible.single.plain, 'Say. This.');
    await s.setExpression(mode: 'off');
    expect(await SpeechDirector(s).passages(Stream.fromIterable(chunks)).map((part) => part.text).toList(), chunks);
  });

  test('replay cache respects delivery boundaries even when joined words are identical', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('openai');
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    await s.setExpression(mode: 'directed');
    final first = await SpeechDirector(s).prepare('[happy] A [sad] B C');
    final next = await SpeechDirector(s).prepare('[happy] A B [sad] C');
    expect(first.spoken, next.spoken);
    expect(first.requests.first.text, 'A');
    expect(next.requests.first.text, 'A B');
    expect(first.cacheKey, isNot(next.cacheKey));
    final folder = await Directory.systemTemp.createTemp('fpai-expression-replay-');
    addTearDown(() => folder.delete(recursive: true));
    final audio = await File('${folder.path}/last.wav').create();
    final cache = TtsReplayCache()..store(audio, messageId: 'msg', textHash: first.replayKey(s), voice: 'echo', engine: 'openai', speed: 1);
    File? lookup(SpeechPlan plan) => cache.hit(messageId: 'msg', textHash: plan.replayKey(s), voice: 'echo', engine: 'openai', speed: 1);
    expect(lookup(first), same(audio));
    expect(lookup(next), isNull);
    await s.setExpression(intensity: 15);
    expect(lookup(await SpeechDirector(s).prepare('[happy] A [sad] B C')), isNull);
    await s.setExpression(mode: 'off');
    expect(lookup(await SpeechDirector(s).prepare('[happy] A [sad] B C')), isNull);
    await s.setOpenaiTtsModel('tts-1');
    expect(lookup(first), isNull);
  });

  test('inline italics belong to the words and trailing descriptions never control the next speaker', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      final p = await SpeechDirector(s).prepare('"I am *happy*. Take a *breath*."');
      expect(p.plain, 'I am happy. Take a breath.');
      expect((await SpeechDirector(s).prepare('"*whispers* Listen."')).lines.single.style, 'whisper');
    }
    await s.setTtsNarrateQuotedOnly(true);
    final result = await SpeechDirector(s).prepare('"Stay," the guard whispered. "Ready?"');
    expect(result.lines.map((l) => l.style), ['whisper', 'neutral']);
    expect(result.plain, 'Stay, Ready?');
    for (final attribution in ['whispered Mara', 'my friend whispered', 'their son whispered', '*she whispered*']) {
      final part = await SpeechDirector(s).prepare('"Stay," $attribution. "Ready?"');
      expect(part.lines.map((l) => l.style), ['whisper', 'neutral'], reason: attribution);
    }
  });

  test('long instructed lines keep their words and style within provider limits', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('openai');
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    await s.setExpression(mode: 'directed');
    final words = ('We meet again. ' * 320).trim();
    final long = await SpeechDirector(s).prepare('[happy] $words');
    expect(long.requests.length, 2);
    expect(long.requests.map((l) => l.text).join(' '), words);
    expect(long.requests.every((l) => l.text.length <= 4096 && l.instruction!.contains('happy')), isTrue);
    final tokens = 'A${'𝄞' * 3100}';
    final unicode = await SpeechDirector(s).prepare('[slow] $tokens');
    expect(unicode.requests.map((l) => l.text).join(), tokens);
    expect(unicode.requests.first.text.length, 4095);
  });

  test('prompt gate permits character replies including Continue and excludes impersonation, bots and facilitators', () {
    GenTurn turn(GenerationMode mode, {bool autonomous = false}) =>
        GenTurn(mode: mode, guestSpeaker: null, epoch: 1, autonomous: autonomous, directUserSend: !autonomous);
    expect(TurnBlocks.allowsSpeechCues(turn(GenerationMode.normal)), isTrue);
    expect(TurnBlocks.allowsSpeechCues(turn(GenerationMode.normal, autonomous: true)), isTrue);
    expect(TurnBlocks.allowsSpeechCues(turn(GenerationMode.normal)..regenCritique = 'Shorter'), isTrue);
    expect(TurnBlocks.allowsSpeechCues(turn(GenerationMode.continue_)), isTrue);
    expect(TurnBlocks.allowsSpeechCues(turn(GenerationMode.impersonate)), isFalse);
    final bot = turn(GenerationMode.normal)..botCard = const BotCardSnapshot(scope: '', instructions: '', description: '', personality: '', examples: '');
    final scene = turn(GenerationMode.continue_)
      ..scenarioCard = const ScenarioCardSnapshot(setting: '', rules: '', description: '', personality: '', examples: '');
    expect(TurnBlocks.allowsSpeechCues(bot), isFalse);
    expect(TurnBlocks.allowsSpeechCues(scene), isFalse);
  });

  test('local classifier discovery prefers native weights and can reuse a legacy snapshot without downloading', () async {
    final temp = await Directory.systemTemp.createTemp('fpai-voice-emotion-');
    addTearDown(() => temp.delete(recursive: true));
    Future<(String, String)?> resolve() => OnnxEmotionEngine.installedFiles(temp.path);
    expect(await resolve(), isNull);
    final legacy = await File('${temp.path}/snapshot/onnx/model.onnx').create(recursive: true);
    expect(await resolve(), isNull);
    final tokens = await File('${temp.path}/snapshot/tokenizer.json').create();
    expect(await resolve(), (legacy.path, tokens.path));
    final model = await File('${temp.path}/native/model.onnx').create(recursive: true);
    final vocab = await File('${temp.path}/native/vocab.txt').create();
    expect(await resolve(), (model.path, vocab.path));
  });

  test('italics at the end of quotes are spoken even when they match directions or sounds', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        if (engine == 'elevenlabs') await s.setElevenlabsModel('eleven_v3');
        for (final quoted in [false, true]) {
          await s.setTtsNarrateQuotedOnly(quoted);
          for (final text in ['"I am *happy*"', '“I am *happy*”', '"Take a *breath*"', '"I feel *warm* today."']) {
            final plan = await SpeechDirector(s).prepare(text);
            expect(plan.plain, text.substring(1, text.length - 1).replaceAll('*', ''), reason: '$mode $engine $text');
            expect(plan.lines.single.sound, isNull);
          }
        }
      }
    }
  });

  test('asterisk cues may start an indented line or introduce a quotation', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [false, true]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final engine in ['piper', 'zonos3']) {
          await s.setTtsEngine(engine);
          for (final text in ['She turned\n  *whispers* Listen.', 'She turned *whispers* "Listen."', 'She turned “*whispers* Listen.”']) {
            final p = await SpeechDirector(s).prepare(text);
            expect(p.plain, 'She turned Listen.', reason: text);
            expect(p.lines.last.style, engine == 'zonos3' ? 'whisper' : 'neutral');
          }
        }
      }
    }
  });

  test('a call never reads the remainder of a nested aside after sentence splitting', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed');
    await s.setTtsEngine('zonos3');
    for (final hidden in [
      '[OOC: [happy] Wait. Private.]',
      '(ooc: (Try (again)). Private.)',
      '[OOC: [[pause 500]] Wait. Private.]',
      '[OOC: ${'aside ' * 600}Wait. Private.]',
      '<think>Wait. Private.</think>',
      '<reasoning>Wait. Private.</reasoning>',
    ]) {
      final raw = 'Before. $hidden Hello.';
      final sentenceParts = <String>[];
      final tail = drainCompleteSentences(raw, sentenceParts.add);
      if (tail.isNotEmpty) sentenceParts.add(tail);
      expect(sentenceParts.length, greaterThan(2));
      final d = SpeechDirector(s);
      final heard = await d.passages(Stream.fromIterable(sentenceParts)).asyncMap(d.preparePassage).toList();
      expect(heard.expand((p) => p.lines).map((l) => l.text).join(' '), 'Before. Hello.', reason: hidden.substring(0, 14));
      expect((await SpeechDirector(s).prepare(raw)).plain, 'Before. Hello.');
    }
  });

  test('capitalized words starting a quotation are prose, including common directions', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final text in ['"*Happy* birthday!"', '“*Slow* down.”', '"*Warm* wishes!"', '"*Happy*"']) {
        final plan = await SpeechDirector(s).prepare(text);
        expect(plan.plain, text.substring(1, text.length - 1).replaceAll('*', ''));
        expect(plan.lines.single.nativeControl, isNull);
      }
    }
  });

  test('an intervening action guides the right quote, including a split sentence', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    await s.setTtsNarrateQuotedOnly(true);
    for (final (raw, expected) in [
      ('"I know." She smiled warmly. "Welcome back!"', ['neutral', 'happy']),
      ('"Stay," the tall guard whispered. "Ready?"', ['whisper', 'neutral']),
      ('"Stay," she whispered, "do not move."', ['whisper']),
      ('"Ready?" she whispered. "Go!"', ['whisper', 'neutral']),
      ('"Ready?" Mara whispered. "Go!"', ['whisper', 'neutral']),
      ('"Stay." She whispered, "Do not move."', ['neutral', 'whisper']),
    ]) {
      final p = await SpeechDirector(s).prepare(raw);
      expect(p.lines.map((l) => l.style), expected, reason: raw);
      if (raw.contains('do not move.')) expect(p.plain, 'Stay, do not move.');
    }
  });

  test('a cue on its own call line reaches the next sentence and stop cancels the source', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed');
    await s.setTtsEngine('zonos3');
    final d = SpeechDirector(s);
    final parts = <String>[];
    final tail = drainCompleteSentences('*whispers*\nListen.', parts.add);
    expect(tail, 'Listen.');
    parts.add(tail);
    final plans = await d.passages(Stream.fromIterable(parts)).asyncMap(d.preparePassage).toList();
    expect(plans.first.plain, isEmpty);
    expect(plans.last.plain, 'Listen.');
    expect(plans.last.lines.single.style, 'whisper');
    var cancelled = false;
    final stream = StreamController<String>(
      onCancel: () {
        cancelled = true;
      },
    );
    final next = SpeechDirector(s).passages(stream.stream).first;
    stream.add('First sentence.');
    expect((await next).text, 'First sentence.');
    expect(cancelled, isTrue);
    await stream.close();
  });

  test('queued broadcast fragments keep their delivery during an asynchronous emotion read', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic');
    await s.setTtsEngine('zonos3');
    final source = StreamController<String>.broadcast();
    final reading = Completer<void>();
    final release = Completer<String?>();
    final d = SpeechDirector(
      s,
      readEmotion: (text) {
        if (!reading.isCompleted) reading.complete();
        return release.future;
      },
    );
    final hearing = d.passages(source.stream).asyncMap(d.preparePassage).expand((p) => p.lines).toList();
    source.add('"Hello."');
    await reading.future;
    source.add('"[slow] ${'Wait. ' * 370}');
    source.add('Come here." "[neutral] Next."');
    release.complete(null);
    await source.close();
    final lines = await hearing;
    expect(lines.map((l) => l.style), ['neutral', 'slow', 'slow', 'neutral']);
    expect(lines.last.text, 'Next.');
  });
}
