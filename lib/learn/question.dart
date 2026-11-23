class Question {
  final String id, kind, prompt, answer, topic;
  final List<String>? options;
  final String? explanation;
  const Question({
    required this.id,
    required this.kind,
    required this.prompt,
    required this.answer,
    required this.topic,
    this.options,
    this.explanation,
  });

  factory Question.fromJson(Map j) => Question(
        id: '${j['id']}',
        kind: '${j['kind']}',
        prompt: '${j['prompt']}',
        answer: '${j['answer']}',
        topic: '${j['topic']}',
        options: (j['options'] as List?)?.map((e) => '$e').toList(),
        explanation: j['explanation'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'prompt': prompt,
        'answer': answer,
        'topic': topic,
        if (options != null) 'options': options,
        if (explanation != null) 'explanation': explanation,
      };
}
