/// Temas de «Completar tu historia». Cada uno crea hitos con fecha de solo año.
class CompleteStoryTopic {
  const CompleteStoryTopic({
    required this.id,
    required this.label,
    required this.categoryId,
    required this.questions,
  });

  final String id;
  final String label;
  final String categoryId;
  final List<String> questions;
}

const kCompleteStoryTopics = <CompleteStoryTopic>[
  CompleteStoryTopic(
    id: 'formacion',
    label: 'Formación',
    categoryId: 'graduacion',
    questions: [
      '¿Qué estudiaste o qué etapa de formación recuerdas?',
      '¿Qué te quedó de aquellos años?',
    ],
  ),
  CompleteStoryTopic(
    id: 'trabajo',
    label: 'Trabajo',
    categoryId: 'trabajo',
    questions: [
      '¿Qué trabajo o cambio laboral quieres contar?',
      '¿Qué recuerdas de esos días?',
    ],
  ),
  CompleteStoryTopic(
    id: 'mudanzas',
    label: 'Mudanzas',
    categoryId: 'mudanza',
    questions: [
      '¿A dónde te mudaste?',
      '¿Cómo fue aquel cambio?',
    ],
  ),
  CompleteStoryTopic(
    id: 'amigos',
    label: 'Amigos',
    categoryId: 'amigos',
    questions: [
      '¿A quién quieres recordar?',
      '¿Qué momento con esa persona quieres guardar?',
    ],
  ),
  CompleteStoryTopic(
    id: 'familia',
    label: 'Familia',
    categoryId: 'familia',
    questions: [
      '¿Qué momento de familia quieres contar?',
      '¿Quién estaba y qué ocurrió?',
    ],
  ),
  CompleteStoryTopic(
    id: 'viajes',
    label: 'Viajes',
    categoryId: 'viajes',
    questions: [
      '¿A dónde viajaste?',
      '¿Qué te llevaste de ese viaje?',
      '¿Con quién fuiste, si quieres nombrarlo?',
    ],
  ),
];

/// Relato del hito: cada respuesta va debajo de su pregunta.
String completeStoryNarrative(CompleteStoryTopic topic, List<String> answers) {
  final parts = <String>[];
  for (var i = 0; i < topic.questions.length; i++) {
    final answer = i < answers.length ? answers[i].trim() : '';
    if (answer.isEmpty) continue;
    parts.add('${topic.questions[i]}\n$answer');
  }
  return parts.join('\n\n');
}

bool completeStoryYearIsValid(int? year, {DateTime? now}) {
  if (year == null) return false;
  final current = (now ?? DateTime.now()).year;
  return year >= 1900 && year <= current;
}
