import 'spark_ai_service.dart';

class StudyPlannerService {
  static Future<String> generatePlan({
    required String subject,
    required String examDate,
    required String hours,
  }) async {
    if (subject.trim().isEmpty ||
        examDate.trim().isEmpty ||
        hours.trim().isEmpty) {
      return 'Please complete all study planner fields.';
    }

    final today = DateTime.now().toIso8601String().split('T').first;

    final prompt =
        '''
You are SparkAI, a personalized academic study planner.

Create a realistic study plan using these details:

Current Date: $today
Subject: $subject
Exam Date: $examDate
Available Study Hours Per Day: $hours

Requirements:
- Daily study schedule.
- Important topics and learning objectives.
- Practice sessions.
- Revision sessions.
- Short study breaks.
- Final exam preparation.
- Practical tips for improving performance.

Do not exceed the available daily study hours.
Do not schedule study sessions after the exam date.
If the exam date has passed, explain the problem.
If the syllabus is unknown, clearly label suggested topics.
Do not invent an official syllabus.
Keep the plan clear and achievable.
''';

    try {
      return await SparkAIService.generateAcademicContent(prompt: prompt);
    } on SparkAIException catch (e) {
      return e.message;
    } catch (_) {
      return 'Unable to generate a study plan. Please try again.';
    }
  }
}
