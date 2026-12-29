// Collects every text the app can show, from the source code.
//
//   dart --packages=.dart_tool/package_config.json tools/l10n/extract.dart            # writes tools/l10n/keys.json, reports changes
//   dart --packages=.dart_tool/package_config.json tools/l10n/extract.dart --unsure   # also lists text-like strings it did NOT take
//
// A string is taken when it is `'..'.tr` / `.trf`, or sits in a spot that is shown
// (a label:, title:, message:... argument, a CsLabel('..'), a displayName getter).
// keys_extra.json holds the rest: texts built by the server, or by hand.
// ignore_for_file: depend_on_referenced_packages, avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

const shownArgs = {
  'label', 'offLabel', 'title', 'subtitle', 'message', 'eyebrow', 'description', 'desc', 'name', 'detail',
  'actionLabel', 'hintText', 'labelText', 'helperText', 'errorText', 'body', 'text', 'caption', 'tagline',
  'headline', 'effect', 'hint', 'shortName', 'displayName', 'blurb', 'summary', 'perk', 'badge', 'tag', 'unit',
  'semanticLabel', 'tooltip', 'semanticsLabel', 'header', 'note', 'flavor', 'counter', 'offTitle', 'empty',
};
const shownGetters = {
  'displayName', 'description', 'label', 'title', 'subtitle', 'rarityName', 'shortName', 'tagline', 'name',
  'shortDescription', 'effect', 'hint', 'message', 'statusLabel', 'blurb', 'detail', 'headline',
};
final shownCtors = RegExp(r'^(Cs(Label|Meta|Chip|Toast|Headline|Section\w*|Tabs?|PrismText|RowLabel)|Text)$');
final skipCalls = RegExp(r'^(AppLogger|debugPrint|print|assert|RegExp|Exception|StateError|ArgumentError|track\w*|log\w*|setKey|recordError|ValueKey|Key|PageStorageKey)$');

/// In these files any sentence-like string is something the player reads.
final _uiFiles = RegExp(r'^lib/(screens|widgets|ui|providers)/|^lib/main\.dart|bloc/auth/|models/(battle_pass|user_profile)\.dart|services/comeback');

/// Names, ids and developer texts that look like sentences.
final _neverText = RegExp(r'services/analytics/|bloc/coins/|ui/cs/cs_(brand|motion)');

class V extends RecursiveAstVisitor<void> {
  V(this.path);
  final String path;
  final keys = <String>{};
  final unsure = <String>{};

  void take(StringLiteral n, String? value) {
    if (_neverText.hasMatch(path)) return;
    if (value == null || !RegExp(r'\p{L}{2}', unicode: true).hasMatch(value.replaceAll(RegExp(r'\{\w+\}'), ''))) return;
    if (_shown(n) || (_uiFiles.hasMatch(path) && !_skipped(n) && RegExp(r'^[A-Z][a-z]|[a-z] [a-z]').hasMatch(value))) {
      keys.add(value);
    } else if (RegExp(r'^[A-Z][a-z]|[a-z] [a-z]').hasMatch(value) && !_skipped(n)) {
      unsure.add('$path: $value');
    }
  }

  bool _skipped(AstNode n) {
    for (AstNode? p = n.parent; p != null && p is! FunctionBody; p = p.parent) {
      if (p is MethodInvocation && (skipCalls.hasMatch(p.methodName.name) || skipCalls.hasMatch('${p.target}'))) return true;
      if (p is InstanceCreationExpression && skipCalls.hasMatch('${p.constructorName}'.split('.').first)) return true;
      if (p is ThrowExpression || p is Directive || p is Annotation) return true;
    }
    return false;
  }

  bool _shown(StringLiteral n) {
    AstNode child = n;
    AstNode? p = n.parent;
    // Through (a ? 'x' : 'y'), x ?? 'y', ['a', 'b'] and switch arms.
    while (p is ParenthesizedExpression ||
        (p is ConditionalExpression && p.condition != child) ||
        (p is BinaryExpression && p.operator.lexeme == '??') ||
        p is ListLiteral ||
        (p is SwitchExpressionCase && p.expression == child) ||
        p is SwitchExpression ||
        p is IfElement ||
        p is RecordLiteral) {
      child = p!;
      p = p.parent;
    }
    if (p is PropertyAccess && p.propertyName.name == 'tr') return true;
    if (p is MethodInvocation && p.target == child && p.methodName.name == 'trf') return true;
    if (_skipped(n)) return false;
    if (p is NamedArgument) return shownArgs.contains(p.name.lexeme);
    if (p is ArgumentList) {
      final call = p.parent;
      final name = call is InstanceCreationExpression
          ? '${call.constructorName}'.split('.').first
          : call is MethodInvocation
              ? (call.target is SimpleIdentifier && '${call.target}'.startsWith('Cs') ? '${call.target}' : call.methodName.name)
              : '';
      return shownCtors.hasMatch(name.replaceFirst('const ', ''));
    }
    // String get displayName => ... / { switch ... return 'x'; }
    if (p is ExpressionFunctionBody || p is ReturnStatement) {
      final m = n.thisOrAncestorOfType<MethodDeclaration>();
      return m != null && m.isGetter && shownGetters.contains(m.name.lexeme);
    }
    return false;
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral n) {
    if (n.parent is! AdjacentStrings) take(n, n.value);
  }

  @override
  void visitAdjacentStrings(AdjacentStrings n) {
    take(n, n.stringValue);
    if (n.stringValue == null) super.visitAdjacentStrings(n);
  }

  @override
  void visitStringInterpolation(StringInterpolation n) {
    final src = n.toSource();
    if (_shown(n) && RegExp(r'[A-Za-z]{3,}').hasMatch(src.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), ''))) {
      unsure.add('$path: GLUED $src');
    }
    super.visitStringInterpolation(n);
  }
}

void main(List<String> args) {
  final keys = <String, List<String>>{};
  final unsure = <String>{};
  final files = Directory('lib').listSync(recursive: true).whereType<File>().map((f) => f.path.replaceAll('\\', '/'))
      .where((p) => p.endsWith('.dart') && !p.endsWith('.g.dart') && !p.endsWith('.freezed.dart') && !p.startsWith('lib/l10n/'))
      .toList()..sort();
  for (final path in files) {
    final v = V(path);
    parseString(content: File(path).readAsStringSync(), throwIfDiagnostics: false).unit.accept(v);
    for (final k in v.keys) {
      (keys[k] ??= []).add(path.substring(4));
    }
    unsure.addAll(v.unsure);
  }
  final extra = File('tools/l10n/keys_extra.json');
  if (extra.existsSync()) {
    for (final k in (jsonDecode(extra.readAsStringSync()) as List).cast<String>()) {
      (keys[k] ??= []).add('extra');
    }
  }
  final skip = File('tools/l10n/keys_skip.json');
  if (skip.existsSync()) (jsonDecode(skip.readAsStringSync()) as List).forEach(keys.remove);

  File('tools/l10n/keys.json').writeAsStringSync('${const JsonEncoder.withIndent(' ').convert({for (final e in keys.entries) e.key: e.value.first})}\n');
  print('${keys.length} texts, ${keys.keys.fold<int>(0, (n, k) => n + k.split(' ').length)} words');
  if (args.contains('--unsure')) {
    unsure.where((u) => !keys.containsKey(u.substring(u.indexOf(': ') + 2))).forEach(print);
  }
  for (final f in Directory('assets/l10n').listSync().whereType<File>()) {
    final have = (jsonDecode(f.readAsStringSync()) as Map).keys.toSet();
    print('${f.uri.pathSegments.last}: missing ${keys.keys.where((k) => !have.contains(k)).length}, unused ${have.where((k) => !keys.containsKey(k)).length}');
  }
}
