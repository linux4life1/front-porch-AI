// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/chargen/creator_template.dart';
import 'package:front_porch_ai/services/chargen/creator_template_schema.dart';

String chargenTemplatesDir(String root) => p.join(root, 'chargen', 'templates');

class TemplateRefused implements Exception {
  const TemplateRefused(this.status, this.message, {this.reason});

  final int status;
  final String message;

  final String? reason;

  @override
  String toString() => 'TemplateRefused($status): $message';
}

TemplateRefused? templateNameRefusal(String name) {
  final problem = templateNameProblem(name);
  if (problem == null) return null;
  return builtInTemplateName(templateSlug(name)) != null
      ? TemplateRefused(409, problem, reason: 'builtIn')
      : TemplateRefused(400, problem);
}

const String _gone = 'This template is not there any more.';

class ChargenTemplateLibrary {
  const ChargenTemplateLibrary(this.dir);

  final String dir;

  static ChargenTemplateLibrary? under(String? root) =>
      root == null || root.isEmpty ? null : ChargenTemplateLibrary(chargenTemplatesDir(root));

  static final Map<String, Future<void>> _writes = {};

  Future<List<CreatorTemplate>> listMine() async {
    final List<FileSystemEntity> entries;
    try {
      final folder = Directory(dir);
      if (!await folder.exists()) return [];
      entries = await folder.list(followLinks: false).toList();
    } on FileSystemException catch (e) {
      debugPrint('[Templates] cannot list $dir: $e');
      return [];
    }
    final mine = <CreatorTemplate>[];
    for (final entry in entries) {
      if (entry is Link) continue;
      final base = p.basename(entry.path);
      if (!base.endsWith('.json') || base.length == '.json'.length) continue;
      final slug = base.substring(0, base.length - '.json'.length);
      if (builtInTemplate(slug) != null) {
        debugPrint('[Templates] ${entry.path} is named like a built-in; skipped');
        continue;
      }
      mine.add(await _open(entry.path, slug));
    }
    return mine..sort(_newestFirst);
  }

  Future<List<CreatorTemplate>> list() async => [...await listMine(), ...kBuiltInTemplates];

  Future<CreatorTemplate?> read(String slug) async {
    final path = _pathOf(slug);
    if (path == null || builtInTemplate(slug) != null) return null;
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound || type == FileSystemEntityType.link) {
      return null;
    }
    return _open(path, slug);
  }

  Future<({CreatorTemplate template, bool replaced})> save(
    String name,
    Map<String, Object?> form, {
    String? basedOn,
    DateTime? now,
  }) async {
    final refused = templateNameRefusal(name);
    if (refused != null) throw refused;
    final slug = templateSlug(name);
    return _inLine(() async {
      final stored = await read(slug);
      final base = basedOn == null || basedOn == slug ? null : builtInTemplate(basedOn) ?? await read(basedOn);
      final template = CreatorTemplate(
        slug: slug,
        name: name.trim(),
        savedAt: (now ?? DateTime.now()).toUtc(),
        form: mergeTemplateForms([
          if (stored != null && !stored.broken) stored.form,
          if (base != null && !base.broken) base.form,
          form,
        ]),
      );
      await _write(template);
      return (template: template, replaced: stored != null);
    });
  }

  Future<CreatorTemplate> rename(String slug, String name) async {
    final builtIn = builtInTemplateName(slug);
    if (builtIn != null) {
      throw TemplateRefused(409, "$builtIn is a built-in template and can't be changed.", reason: 'builtIn');
    }
    final refused = templateNameRefusal(name);
    if (refused != null) throw refused;
    final to = templateSlug(name);
    return _inLine(() async {
      final stored = await read(slug);
      if (stored == null) throw const TemplateRefused(404, _gone);
      if (stored.broken) {
        throw const TemplateRefused(409, "$kTemplateUnreadable, so it can only be deleted.", reason: 'broken');
      }
      if (to != slug && await _exists(p.join(dir, '$to.json'))) {
        throw const TemplateRefused(409, kTemplateTakenProblem, reason: 'taken');
      }
      final renamed = stored.renamed(to, name.trim());
      await _write(renamed);
      if (to != slug) await File(p.join(dir, '$slug.json')).delete();
      return renamed;
    });
  }

  Future<void> delete(String slug) async {
    final builtIn = builtInTemplateName(slug);
    if (builtIn != null) {
      throw TemplateRefused(409, "$builtIn is a built-in template and can't be deleted.", reason: 'builtIn');
    }
    final path = _pathOf(slug);
    if (path == null) throw const TemplateRefused(404, _gone);
    return _inLine(() async {
      if (!await _exists(path)) throw const TemplateRefused(404, _gone);
      await _remove(path);
    });
  }

  String? _pathOf(String slug) {
    if (slug.isEmpty || slug.startsWith('.') || RegExp(r'[\\/:*?"<>|\x00-\x1F]').hasMatch(slug)) {
      return null;
    }
    return p.join(dir, '$slug.json');
  }

  static Future<bool> _exists(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) != FileSystemEntityType.notFound;

  static Future<CreatorTemplate> _open(String path, String slug) async {
    try {
      return CreatorTemplate.fromFile(slug, await File(path).readAsString());
    } on FileSystemException catch (e) {
      return CreatorTemplate.unreadable(slug, e.message);
    } on FormatException catch (e) {
      return CreatorTemplate.unreadable(slug, e.message);
    }
  }

  static int _newestFirst(CreatorTemplate a, CreatorTemplate b) {
    final at = a.savedAt;
    final bt = b.savedAt;
    if (at != null && bt != null && at != bt) return bt.compareTo(at);
    if (at == null && bt != null) return 1;
    if (at != null && bt == null) return -1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  Future<T> _inLine<T>(Future<T> Function() write) {
    final key = p.canonicalize(dir);
    final run = (_writes[key] ?? Future<void>.value()).then((_) => write());
    _writes[key] = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _write(CreatorTemplate t) async {
    await Directory(dir).create(recursive: true);
    final target = p.join(dir, '${t.slug}.json');
    final temp = File('$target.tmp');
    await temp.writeAsString(const JsonEncoder.withIndent('  ').convert(t.toFile()), flush: true);
    try {
      await temp.rename(target);
    } on FileSystemException {
      final aside = '$target.bak';
      try {
        await _move(target, aside);
        await temp.rename(target);
      } on FileSystemException catch (e) {
        debugPrint('[Templates] could not write $target: $e');
        if (await _exists(aside) && !await _exists(target)) {
          try {
            await _move(aside, target);
          } on FileSystemException catch (e) {
            debugPrint('[Templates] the old copy is at $aside: $e');
          }
        }
        rethrow;
      }
      try {
        await _remove(aside);
      } on FileSystemException catch (e) {
        debugPrint('[Templates] the old copy is still at $aside: $e');
      }
    }
  }

  static Future<void> _move(String from, String to) async {
    final type = await FileSystemEntity.type(from, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      await _entity(from, type).rename(to);
    }
  }

  static Future<void> _remove(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      await _entity(path, type).delete();
    }
  }

  static FileSystemEntity _entity(String path, FileSystemEntityType type) => type == FileSystemEntityType.directory
      ? Directory(path)
      : type == FileSystemEntityType.link
      ? Link(path)
      : File(path);
}
