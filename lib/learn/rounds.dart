/// Round models for /rounds. The server doesn't tag a round with its type,
/// so Round.fromJson takes the type that was requested.
class Qref {
  final String q, topic;
  const Qref(this.q, this.topic);
}

abstract class Round {
  final List<Qref> qs;
  final String? explanation;
  const Round(this.qs, this.explanation);

  static Round fromJson(String type, Map j) {
    final qs = ((j['qs'] as List?) ?? [])
        .map((e) => Qref('${(e as Map)['q']}', '${e['topic']}'))
        .toList();
    final ex = j['explanation'] as String?;
    List<String> strs(Object? l) => (l as List).map((e) => '$e').toList();
    switch (type) {
      case 'sprint':
        return SprintRound('${j['prompt']}', j['truth'] == true, qs, ex);
      case 'quiz':
        return QuizRound('${j['prompt']}', strs(j['options']), '${j['answer']}', qs, ex);
      case 'pop':
        return PopRound('${j['prompt']}', strs(j['options']), '${j['answer']}', qs, ex);
      case 'match':
        return MatchRound(
            (j['pairs'] as List).map((p) => ('${(p as Map)['left']}', '${p['right']}')).toList(),
            qs,
            ex);
      case 'sort':
        final b = strs(j['buckets']);
        if (b.length < 2) throw const FormatException('a sort round needs 2 buckets');
        return SortRound(
            (b[0], b[1]),
            (j['cards'] as List)
                .map((c) => ('${(c as Map)['text']}', (c['bucket'] as num).toInt()))
                .toList(),
            qs,
            ex);
      case 'order':
        return OrderRound('${j['prompt']}', strs(j['items']), strs(j['answer']), qs, ex);
      case 'spell':
        return SpellRound('${j['clue']}', '${j['answer']}', qs, ex);
    }
    throw FormatException('unknown round type $type');
  }
}

class SprintRound extends Round {
  final String prompt;
  final bool truth;
  const SprintRound(this.prompt, this.truth, super.qs, super.ex);
}

class QuizRound extends Round {
  final String prompt, answer;
  final List<String> options;
  const QuizRound(this.prompt, this.options, this.answer, super.qs, super.ex);
}

class PopRound extends QuizRound {
  const PopRound(super.prompt, super.options, super.answer, super.qs, super.ex);
}

class MatchRound extends Round {
  final List<(String, String)> pairs; // (left, right)
  const MatchRound(this.pairs, super.qs, super.ex);
}

class SortRound extends Round {
  final (String, String) buckets;
  final List<(String, int)> cards; // (text, bucket 0|1)
  const SortRound(this.buckets, this.cards, super.qs, super.ex);
}

class OrderRound extends Round {
  final String prompt;
  final List<String> items, answer;
  const OrderRound(this.prompt, this.items, this.answer, super.qs, super.ex);
}

class SpellRound extends Round {
  final String clue, answer;
  const SpellRound(this.clue, this.answer, super.qs, super.ex);
}

class CatalogTopic {
  final String id, name;
  final int count;
  const CatalogTopic(this.id, this.name, this.count);
}

class Catalog {
  final List<CatalogTopic> topics;
  final Map<String, bool> types; // type -> available
  const Catalog(this.topics, this.types);

  factory Catalog.fromJson(Map j) => Catalog(
        ((j['topics'] as List?) ?? [])
            .map((t) => CatalogTopic('${(t as Map)['id']}', '${t['name']}', (t['count'] as num).toInt()))
            .toList(),
        {for (final t in (j['types'] as List?) ?? []) '${(t as Map)['type']}': t['available'] == true},
      );
}
